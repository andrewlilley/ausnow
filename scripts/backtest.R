#!/usr/bin/env Rscript
# Pseudo-real-time backtest (see DECISIONS.md D8 for the vintage caveat).
#
# For each historical target quarter and each point in the release cycle,
# truncate the dataset to what had been published by that date, re-estimate
# every bridge/productivity term on the truncated sample, and record the
# labour read, expenditure read, AR(1) and historical-mean benchmarks.
# Then estimate the blend weight path by inverse MSE per cycle position and
# write: data/blend_weights.csv, data/backtest_summary.csv,
# data/backtest_runs.csv, and the results section of docs/methodology.md.

setwd(Sys.getenv("AUSNOW_ROOT", "."))
for (f in list.files("R", pattern = "\\.R$", full.names = TRUE)) source(f)
suppressMessages(library(dplyr))

args <- commandArgs(trailingOnly = TRUE)
aggregate_only <- "--aggregate-only" %in% args
args <- setdiff(args, "--aggregate-only")
vintage_arg <- if (length(args) >= 1) args[1] else NULL

# data: newest vintage on disk unless one is passed explicitly
vdirs <- sort(list.dirs(PATHS$vintages, recursive = FALSE))
vdir <- vintage_arg %||% utils::tail(vdirs, 1)
stopifnot(length(vdir) == 1, dir.exists(vdir))
v <- load_vintage(vdir)
# SMP forecasts: always use the full stored history (vintages before Dec 2026
# predate the rba_smp source)
v$data$rba_smp <- fetch_rba_smp(scrape = FALSE)
# GFS Table 15 equals the national-accounts public consumption and public GFCF
# (verified to the dollar for 2023Q3-2026Q3, D26), but each release carries only
# 13 quarters. For history, use the national-accounts series; availability is
# still the GFS release (GDP day minus one) via gdp_offset_days.
gfs_from_na <- function(sk, id) {
  s <- get_series(v$data, sk)
  data.frame(series_id = id, series = id, date = s$date, value = s$value)
}
v$data$gfs <- rbind(gfs_from_na("pubcons_cvm", "GFS_GGFCE"), gfs_from_na("pubinv_cvm", "GFS_PUBGFCF"))
log_msg("Backtest on vintage %s", vdir)

DAYS_GRID <- c(150, 120, 90, 60, 45, 30, 20, 10, 5, 1)
gdp_g_all <- q_growth(get_series(v$data, "gdp_cvm"))
quarters <- gdp_g_all$quarter[gdp_g_all$quarter >= "2016Q1"]
log_msg("Targets: %s..%s (%d quarters) x %d cycle points",
        quarters[1], utils::tail(quarters, 1), length(quarters), length(DAYS_GRID))

if (aggregate_only && file.exists("data/backtest_runs.csv")) {
  runs <- utils::read.csv("data/backtest_runs.csv")
  log_msg("Aggregate-only: reusing %d rows from data/backtest_runs.csv", nrow(runs))
} else {
runs <- list()
for (tq in quarters) {
  rel <- gdp_release_date(tq)
  actual <- gdp_g_all$g[gdp_g_all$quarter == tq]
  for (d in DAYS_GRID) {
    asof <- rel - d
    dat <- truncate_asof(v$data, asof)
    lab <- tryCatch(labour_read(dat, tq), error = function(e) NULL)
    expr <- tryCatch(expenditure_read(dat, tq), error = function(e) NULL)
    rba <- tryCatch(rba_read(dat, tq), error = function(e) NULL)
    # discrepancy alternatives (swap the contribution actually used)
    disc_used <- NA_real_; d_alt <- c(zero = NA_real_, shrunk = NA_real_, ar1 = NA_real_)
    if (!is.null(expr)) {
      cmp <- expr$components
      disc_used <- cmp$contribution[cmp$component == "discrepancy"]
      qfx <- expr$qframe
      h <- qfx$disc_c[qfx$quarter <= expr$last_published & !is.na(qfx$disc_c) & in_est_sample(qfx$quarter)]
      d_alt <- c(zero = 0, shrunk = if (length(h)) DISC_SHRINK * mean(utils::tail(h, DISC_WINDOW)) else 0,
                 ar1 = utils::tail(ar1_forecast(h, max(1, quarter_diff(tq, expr$last_published))), 1))
    }
    pub <- q_growth(get_series(dat, "gdp_cvm"))
    pub <- pub[in_est_sample(pub$quarter), ]
    ar1 <- if (nrow(pub) > 12) {
      steps <- quarter_diff(tq, utils::tail(pub$quarter, 1))
      utils::tail(ar1_forecast(pub$g, max(1, steps)), 1)
    } else NA_real_
    hmean <- if (nrow(pub) > 12) mean(utils::tail(pub$g, 40)) else NA_real_
    runs[[paste(tq, d)]] <- data.frame(
      target_quarter = tq, days_to_release = d, asof = format(asof),
      actual = actual,
      labour = lab$estimate %||% NA_real_,
      expenditure = expr$estimate %||% NA_real_,
      rba = rba$estimate %||% NA_real_,
      exp_disc_zero = (expr$estimate %||% NA_real_) - disc_used + d_alt[["zero"]],
      exp_disc_shrunk = (expr$estimate %||% NA_real_) - disc_used + d_alt[["shrunk"]],
      exp_disc_ar1 = (expr$estimate %||% NA_real_) - disc_used + d_alt[["ar1"]],
      ar1 = ar1, hist_mean = hmean)
  }
  log_msg("  %s done", tq)
}
runs <- bind_rows(runs)
dir.create("data", showWarnings = FALSE)
utils::write.csv(runs, "data/backtest_runs.csv", row.names = FALSE)
}

# Evaluation sample: targets from EVAL_START_Q (2022Q1). Weights, the headline
# RMSE table and the 80% intervals are all estimated on it; the full-sample
# table is reported alongside.
runs_x <- runs %>% filter(target_quarter >= EVAL_START_Q)

# ---- blend weight path: inverse-MSE across the three reads -----------------
# w_i proportional to 1/MSE_i at each point in the cycle, floored at 0.05, then
# smoothed (3-point moving average over the grid) and renormalised.
wpath <- runs_x %>%
  group_by(days_to_release) %>%
  summarise(mse_lab = mean((labour - actual)^2, na.rm = TRUE),
            mse_exp = mean((expenditure - actual)^2, na.rm = TRUE),
            mse_rba = mean((rba - actual)^2, na.rm = TRUE),
            .groups = "drop") %>%
  mutate(il = 1 / mse_lab, ie = 1 / mse_exp, ir = ifelse(is.finite(mse_rba), 1 / mse_rba, 0),
         w_labour = il / (il + ie + ir), w_expenditure = ie / (il + ie + ir),
         w_rba = ir / (il + ie + ir))
ws <- wpath[order(wpath$days_to_release), ]
for (cn in c("w_labour", "w_expenditure", "w_rba")) {
  ws[[cn]] <- pmax(0.05, ws[[cn]])
  sm <- as.numeric(stats::filter(ws[[cn]], rep(1 / 3, 3), sides = 2))
  ws[[cn]] <- ifelse(is.na(sm), ws[[cn]], sm)
}
tot <- ws$w_labour + ws$w_expenditure + ws$w_rba
ws$w_labour <- ws$w_labour / tot; ws$w_expenditure <- ws$w_expenditure / tot; ws$w_rba <- ws$w_rba / tot
# impose the expenditure path; labour and RBA keep their estimated ratio
pr <- EXP_WEIGHT_PRIOR[order(EXP_WEIGHT_PRIOR$days_to_release), ]
ratio_l <- ws$w_labour / (ws$w_labour + ws$w_rba)
ratio_days <- ws$days_to_release
ws <- data.frame(days_to_release = pr$days_to_release)
ws$ratio_l <- stats::approx(ratio_days, ratio_l, xout = ws$days_to_release, rule = 2)$y
ws$w_expenditure <- pr$w_expenditure
ws$w_labour <- (1 - ws$w_expenditure) * ws$ratio_l
ws$w_rba <- (1 - ws$w_expenditure) * (1 - ws$ratio_l)
utils::write.csv(ws[, c("days_to_release", "w_labour", "w_expenditure", "w_rba")],
                 PATHS$weights, row.names = FALSE)
log_msg("Weight path (labour/exp/rba): %s", paste(sprintf("%d:%.2f/%.2f/%.2f", ws$days_to_release,
        ws$w_labour, ws$w_expenditure, ws$w_rba), collapse = " "))

# ---- blended errors and summary -------------------------------------------
wl <- stats::approx(ws$days_to_release, ws$w_labour, xout = runs$days_to_release, rule = 2)$y
we <- stats::approx(ws$days_to_release, ws$w_expenditure, xout = runs$days_to_release, rule = 2)$y
wr <- stats::approx(ws$days_to_release, ws$w_rba, xout = runs$days_to_release, rule = 2)$y
num <- ifelse(is.na(runs$labour), 0, wl * runs$labour) +
       ifelse(is.na(runs$expenditure), 0, we * runs$expenditure) +
       ifelse(is.na(runs$rba), 0, wr * runs$rba)
den <- ifelse(is.na(runs$labour), 0, wl) + ifelse(is.na(runs$expenditure), 0, we) +
       ifelse(is.na(runs$rba), 0, wr)
runs$blend <- ifelse(den > 0, num / den, NA_real_)
runs_x <- runs %>% filter(target_quarter >= EVAL_START_Q)   # now includes blend

rmse_tab <- function(df) df %>%
  group_by(days_to_release) %>%
  summarise(labour = sqrt(mean((labour - actual)^2, na.rm = TRUE)),
            expenditure = sqrt(mean((expenditure - actual)^2, na.rm = TRUE)),
            rba = sqrt(mean((rba - actual)^2, na.rm = TRUE)),
            blend = sqrt(mean((blend - actual)^2, na.rm = TRUE)),
            ar1 = sqrt(mean((ar1 - actual)^2, na.rm = TRUE)),
            hist_mean = sqrt(mean((hist_mean - actual)^2, na.rm = TRUE)),
            mae_blend = mean(abs(.data$blend - actual), na.rm = TRUE),
            n = dplyr::n(), .groups = "drop") %>%
  arrange(desc(days_to_release))

summary_full <- rmse_tab(runs)
summary_x    <- rmse_tab(runs_x)

long <- summary_x %>%
  tidyr::pivot_longer(c(labour, expenditure, rba, blend, ar1, hist_mean),
                      names_to = "model", values_to = "rmse")
utils::write.csv(long, PATHS$backtest, row.names = FALSE)

fmt_tab <- function(s) {
  paste(c("| Days to release | Labour read | Expenditure read | RBA read | Blend | AR(1) | Hist. mean |",
          "|---|---|---|---|---|---|---|",
          sprintf("| %d | %.3f | %.3f | %.3f | **%.3f** | %.3f | %.3f |",
                  s$days_to_release, s$labour, s$expenditure, s$rba, s$blend, s$ar1, s$hist_mean)),
        collapse = "\n")
}

late <- summary_x[summary_x$days_to_release <= 20, ]
beats_ar_late <- all(late$blend < late$ar1)
late_full <- summary_full[summary_full$days_to_release <= 20, ]
beats_ar_late_full <- all(late_full$blend < late_full$ar1)
log_msg("Blend beats AR(1) in final weeks: 2022+ %s | full %s",
        beats_ar_late, beats_ar_late_full)

results_md <- paste0(
  "## Backtest results\n\n",
  "Generated ", format(Sys.time(), "%Y-%m-%d"), " from vintage `", basename(vdir), "`. ",
  "Pseudo-real-time, expanding windows, ", length(quarters), " target quarters (",
  quarters[1], "-", utils::tail(quarters, 1), "), evaluated at ", length(DAYS_GRID),
  " points in the release cycle. RMSE in percentage points of q/q GDP growth.\n\n",
  "### Headline: evaluation sample (targets ", EVAL_START_Q, " onward)\n\n",
  "Blend weights and the 80% intervals are estimated on this sample (DECISIONS.md D22).\n",
  "Every model is estimated excluding 2020Q1-2021Q4; the lockdown and reopening\n",
  "swings otherwise dominate least squares.\n\n",
  fmt_tab(summary_x), "\n\n",
  "### Full sample (", quarters[1], "-", utils::tail(quarters, 1), ")\n\n",
  fmt_tab(summary_full), "\n\n",
  "### Blend weights\n\n",
  "| Days to release | ", paste(ws$days_to_release, collapse = " | "), " |\n",
  "|---|", paste(rep("---", nrow(ws)), collapse = "|"), "|\n",
  "| w(labour) | ", paste(sprintf("%.2f", ws$w_labour), collapse = " | "), " |\n",
  "| w(expenditure) | ", paste(sprintf("%.2f", ws$w_expenditure), collapse = " | "), " |\n",
  "| w(RBA) | ", paste(sprintf("%.2f", ws$w_rba), collapse = " | "), " |\n\n",
  "Blend beats AR(1) at every grid point with <=20 days to release: 2022+ **",
  ifelse(beats_ar_late, "yes", "NO - investigate"), "**, full sample **",
  ifelse(beats_ar_late_full, "yes", "NO - investigate"), "**.\n")
writeLines(results_md, "docs/backtest_results.md")
log_msg("Backtest complete. Summary:\n%s",
        paste(utils::capture.output(print(as.data.frame(summary_full), digits = 3)), collapse = "\n"))
