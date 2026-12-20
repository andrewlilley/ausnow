#!/usr/bin/env Rscript
# One-off backfill of the 16 Nov – 18 Dec 2026 outage (see DECISIONS.md D21).
#
# From 16 Nov 2026 every live run failed to fetch (cached R binaries no longer
# loaded on the ubuntu-26.04 runner) and logged a false "no news" heartbeat, so
# no history rows were written. This script replays each weekday in the gap:
#
#   * Base data: the first good vintage after the outage (2026-12-21).
#   * As-of data for day d: each source cut back to the reference periods
#     released on or before d, using the actual ABS/RBA release dates in
#     data/backfill/release_dates_2026-11_gap.csv. No later revisions are
#     undone (the stated assumption): history before the new period is today's.
#   * Exception, `lfs` (employment, UR): taken from the real Labour Force
#     vintages in github.com/andrewlilley/aus_labour_vintages, so that source is
#     exactly what was published on each day. Hours worked (A84426277X) is not
#     in Table 1, so `hours` uses the no-revisions cut like everything else.
#   * Days with no release write nothing, as a live run would.
#   * Rows are flagged reconstructed = TRUE in nowcast_history.csv and
#     release_impacts.csv; the site draws them differently.
#
# The live 2026-12-21 run's release attribution (one lump of six weeks of
# releases, diffed against the 5 Nov vintage) is recomputed against the last
# reconstructed state. Its nowcast row is kept. final_errors.csv is not touched:
# 2026Q3's error stays scored against the last *live* run (5 Nov).
#
# Usage: Rscript scripts/backfill_gap.R <path/to/aus_labour_vintages/data/abs_6202001>

setwd(Sys.getenv("AUSNOW_ROOT", "."))
for (f in list.files("R", pattern = "\\.R$", full.names = TRUE)) source(f)
suppressMessages(library(dplyr))

args <- commandArgs(trailingOnly = TRUE)
lfs_dir <- if (length(args) >= 1) args[1] else "../aus_labour_vintages/data/abs_6202001"
stopifnot(dir.exists(lfs_dir))

GAP_FROM <- as.Date("2026-11-16")
GAP_TO   <- as.Date("2026-12-18")
LIVE_RUN <- as.Date("2026-12-21")
SEED_VINTAGE <- file.path(PATHS$vintages, "2026-11-05")   # last good live vintage

base <- load_vintage(file.path(PATHS$vintages, format(LIVE_RUN)))
seed_manifest <- utils::read.csv(file.path(SEED_VINTAGE, "manifest.csv"))
cal <- utils::read.csv("data/backfill/release_dates_2026-11_gap.csv")
cal$release_date <- as.Date(cal$release_date)

# ---- release schedule: map each release to the period it added -------------
# For every source, the new periods in the base vintage (beyond what the seed
# vintage held) are matched one-to-one, in order, to that source's releases.
schedule <- list()
for (key in setdiff(names(base$data), "nab")) {
  seed_latest <- as.Date(seed_manifest$latest[seed_manifest$key == key])
  if (length(seed_latest) != 1) stop("no seed manifest entry for ", key)
  new_periods <- sort(unique(base$data[[key]]$date[base$data[[key]]$date > seed_latest]))
  rel <- cal[cal$source_key == key, ]
  rel <- rel[order(rel$release_date), ]
  if (length(new_periods) != nrow(rel))
    stop(sprintf("%s: %d new periods in base vintage but %d releases in calendar",
                 key, length(new_periods), nrow(rel)))
  schedule[[key]] <- list(seed_latest = seed_latest,
                          releases = data.frame(date = rel$release_date,
                                                period = new_periods))
}

# ---- real Labour Force Table 1 vintages ------------------------------------
read_lfs_vintage <- function(path, ids = c("A84423043C", "A84423050A")) {
  raw <- suppressMessages(readxl::read_excel(path, sheet = "Data1", col_names = FALSE,
                                             .name_repair = "minimal"))
  m <- as.data.frame(raw)
  hdr <- as.character(unlist(m[1, ]))
  sid <- as.character(unlist(m[10, ]))
  dates <- as.Date(as.numeric(m[11:nrow(m), 1]), origin = "1899-12-30")
  out <- lapply(ids, function(id) {
    j <- which(sid == id)
    if (length(j) != 1) stop(id, " not found in ", basename(path))
    data.frame(series_id = id, series = hdr[j], date = dates,
               value = suppressWarnings(as.numeric(m[11:nrow(m), j])))
  })
  out <- bind_rows(out)
  out[!is.na(out$date) & !is.na(out$value), ]
}
lfs_vintages <- list(
  seed       = read_lfs_vintage(file.path(lfs_dir, "6202001_2026_sep.xlsx")),
  `2026-11-19` = read_lfs_vintage(file.path(lfs_dir, "6202001_2026_oct.xlsx")),
  `2026-12-17` = read_lfs_vintage(file.path(lfs_dir, "6202001_2026_nov.xlsx"))
)
# sanity: the Nov vintage must reproduce what the live fetch got on 21 Dec
chk <- merge(lfs_vintages$`2026-12-17`, base$data$lfs[, c("series_id", "date", "value")],
             by = c("series_id", "date"))
stopifnot(nrow(chk) > 500, max(abs(chk$value.x - chk$value.y)) < 1e-6)

# ---- as-of data -----------------------------------------------------------
asof_data <- function(d) {
  out <- list()
  for (key in names(schedule)) {
    s <- schedule[[key]]
    released <- s$releases$period[s$releases$date <= d]
    cutoff <- if (length(released)) max(released) else s$seed_latest
    df <- base$data[[key]]
    out[[key]] <- df[df$date <= cutoff, , drop = FALSE]
  }
  lv <- names(lfs_vintages)[-1]
  live_lv <- lv[as.Date(lv) <= d]
  out$lfs <- if (length(live_lv)) lfs_vintages[[max(live_lv)]] else lfs_vintages$seed
  if (!is.null(base$data$nab)) out$nab <- base$data$nab
  list(data = out)
}

# ---- replay ---------------------------------------------------------------
days <- seq(GAP_FROM, GAP_TO, by = "day")
days <- days[!format(days, "%u") %in% c("6", "7")]
prev <- asof_data(GAP_FROM - 3)   # state as of the last pre-outage weekday
n_rows <- 0
for (i in seq_along(days)) {
  d <- days[i]
  cur <- asof_data(d)
  releases <- detect_releases(cur, prev)
  if (is.null(releases) || nrow(releases) == 0) next
  last_pub <- utils::tail(q_growth(get_series(cur$data, "gdp_cvm"))$quarter, 1)
  for (tq in live_targets(last_pub, d)) {
    att <- attribute_releases(cur, prev, releases, tq, d)
    nc <- att$final
    if (is.null(nc)) { log_msg("WARN %s %s: no nowcast", d, tq); next }
    upsert_csv(PATHS$history, history_row(nc, d, reconstructed = TRUE),
               key_cols = c("run_date", "target_quarter"))
    if (!is.null(att$rows) && nrow(att$rows) > 0) {
      keep <- att$rows[abs(att$rows$impact_pp) >= 0.0005 |
                       att$rows$source_key == "natacc", , drop = FALSE]
      if (nrow(keep) > 0) {
        keep$reconstructed <- TRUE
        upsert_csv(PATHS$impacts, keep,
                   key_cols = c("run_date", "source_key", "target_quarter"))
      }
    }
    n_rows <- n_rows + 1
    log_msg("%s %s: blend %.2f (labour %.2f / exp %.2f) after %s", d, tq, nc$blend,
            nc$labour, nc$expenditure, paste(releases$key, collapse = ","))
  }
  prev <- cur
}

# Persist the last reconstructed state as the 18 Dec vintage, so any rerun dated
# 21 Dec diffs against it instead of the 5 Nov vintage (load_prev_vintage takes
# the latest snapshot strictly before the run date).
prev$status <- data.frame(key = names(prev$data), ok = TRUE, stale = FALSE,
                          note = "reconstructed by scripts/backfill_gap.R (DECISIONS.md D21)",
                          latest = as.Date(vapply(prev$data, function(df) format(max(df$date)), "")))
save_vintage(prev, GAP_TO)

# ---- re-attribute the live 21 Dec run against the reconstructed state ------
imps <- utils::read.csv(PATHS$impacts, colClasses = "character")
imps <- imps[imps$run_date != format(LIVE_RUN), , drop = FALSE]
utils::write.csv(imps, PATHS$impacts, row.names = FALSE)
releases <- detect_releases(base, prev)
if (!is.null(releases) && nrow(releases) > 0) {
  last_pub <- utils::tail(q_growth(get_series(base$data, "gdp_cvm"))$quarter, 1)
  for (tq in live_targets(last_pub, LIVE_RUN)) {
    att <- attribute_releases(base, prev, releases, tq, LIVE_RUN)
    if (!is.null(att$rows) && nrow(att$rows) > 0) {
      att$rows$reconstructed <- FALSE
      upsert_csv(PATHS$impacts, att$rows,
                 key_cols = c("run_date", "source_key", "target_quarter"))
    }
  }
  log_msg("Live %s run re-attributed: %s", LIVE_RUN, paste(releases$key, collapse = ","))
} else {
  log_msg("Live %s run: no releases beyond the reconstructed %s state", LIVE_RUN, GAP_TO)
}

# mark the pre-existing live rows explicitly
h <- utils::read.csv(PATHS$history, colClasses = "character")
h$reconstructed[is.na(h$reconstructed) | h$reconstructed == ""] <- "FALSE"
h <- h[order(h$run_date, h$target_quarter), ]
utils::write.csv(h, PATHS$history, row.names = FALSE)
i2 <- utils::read.csv(PATHS$impacts, colClasses = "character")
i2$reconstructed[is.na(i2$reconstructed) | i2$reconstructed == ""] <- "FALSE"
utils::write.csv(i2, PATHS$impacts, row.names = FALSE)

build_site(LIVE_RUN, base)
log_msg("Backfill complete: %d reconstructed history rows", n_rows)
