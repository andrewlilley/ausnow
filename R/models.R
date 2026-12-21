# Models: labour read, expenditure bridge read, blend.
#
# Everything below consumes a `data` object (named list of series data.frames,
# i.e. vintage$data) and is deterministic given that object — the attribution
# engine relies on this: impact of a release = f(with) - f(without).

suppressMessages(library(dplyr))

#' Extract one configured series as data.frame(date, value), sorted.
get_series <- function(data, skey) {
  cfg <- SERIES[[skey]]
  df <- data[[cfg$key]]
  if (is.null(df)) return(NULL)
  out <- df[df$series_id == cfg$id, c("date", "value")]
  out <- out[!is.na(out$value), ]
  if (nrow(out) == 0) return(NULL)
  out <- out[order(out$date), ]
  out[!duplicated(out$date), ]   # same id can appear in several ABS tables
}

#' Business credit (m/m growth-able level) from RBA D2 by name matching.
get_rba_business_credit <- function(data) {
  df <- data$rba_credit
  if (is.null(df)) return(NULL)
  hit <- df[grepl("business", df$series, ignore.case = TRUE) &
            grepl("credit", df$series, ignore.case = TRUE) &
            !grepl("growth|change", df$series, ignore.case = TRUE), ]
  if (nrow(hit) == 0) return(NULL)
  sid <- names(sort(table(hit$series_id), decreasing = TRUE))[1]
  out <- hit[hit$series_id == sid, c("date", "value")]
  out[order(out$date), ]
}

#' Restrict a vintage to what would have been published by `asof`
#' (pseudo-real-time availability; see DECISIONS.md D8).
truncate_asof <- function(data, asof) {
  out <- list()
  for (key in names(data)) {
    lag <- INDICATORS[[key]]$pub_lag_days %||% 35
    df <- data[[key]]
    if (is.null(df) || nrow(df) == 0) { out[key] <- list(df); next }
    if (key == "rba_smp") {
      # forecasts: available from the SMP release, not from the period they cover
      out[[key]] <- df[rba_forecast_date(df) + RBA_SMP_LAG_DAYS <= asof, , drop = FALSE]
      next
    }
    if (key %in% c("natacc", "gva")) {
      # exact rule: quarter Q is available from its scheduled release date
      ud <- unique(df$date)   # per unique date: ~100x faster than per row
      rel_u <- as.Date(vapply(ud, function(d)
        as.character(gdp_release_date(quarter_label(d))), ""))
      rel <- rel_u[match(df$date, ud)]
      out[[key]] <- df[rel <= asof, , drop = FALSE]
      next
    }
    off <- INDICATORS[[key]]$gdp_offset_days
    if (!is.null(off)) {
      # released in GDP week: available `off` days relative to that quarter's GDP
      ud <- unique(df$date)
      av <- as.Date(vapply(ud, function(d)
        as.character(gdp_release_date(quarter_label(d)) + off), ""))
      out[[key]] <- df[av[match(df$date, ud)] <= asof, , drop = FALSE]
      next
    }
    period_end <- if ((INDICATORS[[key]]$freq %||% "M") == "Q") {
      ud <- unique(df$date)
      qe <- as.Date(vapply(ud, function(d) as.character(quarter_end(quarter_label(d))), ""))
      qe[match(df$date, ud)]
    } else {
      fom <- as.Date(format(df$date, "%Y-%m-01"))
      as.Date(format(fom + 32, "%Y-%m-01")) - 1   # end of month
    }
    out[[key]] <- df[period_end + lag <= asof, , drop = FALSE]
  }
  out
}

#' Monthly CPI deflator: new monthly CPI (6401, from Apr 2024) ratio-spliced
#' onto the discontinued Monthly CPI Indicator (6484, Sep 2017 - Sep 2025).
monthly_cpi_deflator <- function(data) {
  new <- get_series(data, "cpi_all")
  old <- get_series(data, "cpi_old_all")
  if (is.null(new) && is.null(old)) return(NULL)
  if (is.null(old)) return(new)
  if (is.null(new)) return(old)
  overlap <- merge(new, old, by = "date", suffixes = c("_new", "_old"))
  if (nrow(overlap) >= 1) {   # any overlap: a missed rescale is a ~21% level break
    ratio <- mean(overlap$value_new / overlap$value_old)
    old$value <- old$value * ratio
  }
  spliced <- rbind(old[old$date < min(new$date), ], new)
  spliced[order(spliced$date), ]
}

# ---- quarterly frame -------------------------------------------------------

#' Quarterly growth (%) of a quarterly-level series.
q_growth <- function(df) {
  if (is.null(df) || nrow(df) < 2) return(data.frame(quarter = character(), g = numeric()))
  df <- df[order(df$date), ]
  data.frame(quarter = quarter_label(df$date[-1]),
             g = 100 * (df$value[-1] / df$value[-nrow(df)] - 1))
}

#' Quarterly growth of a monthly series, AR-filled through target_q, with the
#' ragged-edge shrinkage of DECISIONS.md D19: with only 1-2 months of the target
#' quarter observed, the AR month-fill propagates single-month noise into the
#' quarterly aggregate while the slopes assume a full quarter, so the
#' partial-quarter estimate is shrunk toward the no-in-quarter-data fill in
#' proportion to the unobserved share.
ragged_q_growth <- function(df, target_q) {
  qg <- monthly_to_q_growth(ar_fill_months(df, target_q))
  m_obs <- sum(quarter_label(df$date) == target_q & !is.na(df$value))
  if (m_obs >= 1 && m_obs <= 2) {
    df0 <- df[quarter_label(df$date) != target_q, , drop = FALSE]
    qg0 <- monthly_to_q_growth(ar_fill_months(df0, target_q))
    i <- qg$quarter == target_q; i0 <- qg0$quarter == target_q
    if (any(i) && any(i0))
      qg$growth[i] <- qg0$growth[i0] + (m_obs / 3) * (qg$growth[i] - qg0$growth[i0])
  }
  qg
}

#' Build the quarterly regression frame from a data vintage.
#' target_q: monthly regressors are AR-filled through this quarter.
build_qframe <- function(data, target_q) {
  qcol <- function(df, name) {
    if (is.null(df) || nrow(df) == 0)
      return(data.frame(quarter = character(), v = numeric()) |> stats::setNames(c("quarter", name)))
    stats::setNames(df, c("quarter", name))
  }
  m_growth <- function(skey, deflate_cpi = FALSE) {
    df <- get_series(data, skey)
    if (is.null(df)) return(NULL)
    if (deflate_cpi) {
      cpi <- monthly_cpi_deflator(data)
      if (!is.null(cpi)) {
        mm <- merge(df, cpi, by = "date", suffixes = c("", "_cpi"))
        if (nrow(mm) >= 24) df <- data.frame(date = mm$date, value = mm$value / mm$value_cpi)
      }
    }
    ragged_q_growth(df, target_q)
  }
  q_growth_filled <- function(skey) {
    df <- get_series(data, skey)
    if (is.null(df)) return(NULL)
    qg <- q_growth(df)
    # AR-fill forward to target quarter
    if (nrow(qg) > 0) {
      last_q <- qg$quarter[nrow(qg)]
      while (last_q < target_q) {
        last_q <- shift_quarter(last_q, 1)
        qg <- rbind(qg, data.frame(quarter = last_q, g = ar1_forecast(qg$g[in_est_sample(qg$quarter)], 1)))
      }
    }
    qg
  }

  frames <- list()
  add <- function(nm, df) { if (!is.null(df) && nrow(df) > 0) frames[[nm]] <<- qcol(df, nm) }

  # --- targets (published national accounts) ---
  for (sk in c("gdp_cvm", "hfce_cvm", "dwell_cvm", "otc_cvm", "businv_cvm",
               "pubcons_cvm", "pubinv_cvm", "exports_cvm", "imports_cvm")) {
    nm <- paste0("g_", sub("_cvm", "", sk))
    add(nm, q_growth(get_series(data, sk)))
  }
  for (sk in c("inv_contrib", "disc_contrib")) {
    df <- get_series(data, sk)
    if (!is.null(df)) add(sub("_contrib", "_c", sk),
                          data.frame(quarter = quarter_label(df$date), g = df$value))
  }

  # --- monthly regressors (AR-filled through target quarter) ---
  add("x_hours",      m_growth("hours_idx"))
  add("x_employed",   m_growth("employed"))
  add("x_mhsi_real",  m_growth("mhsi_total", deflate_cpi = TRUE))
  add("x_trade_cred", m_growth("trade_credits"))
  add("x_trade_deb",  m_growth("trade_debits"))
  add("x_approvals",  m_growth("approvals_tot"))

  cred <- get_rba_business_credit(data)
  if (!is.null(cred)) add("x_buscred", monthly_to_q_growth(ar_fill_months(cred, target_q)))

  # --- quarterly partial regressors (AR-filled at quarterly level) ---
  add("x_constr_bldg", q_growth_filled("constr_bldg"))
  add("x_constr_eng",  q_growth_filled("constr_eng"))
  add("x_constr_eng_priv",  q_growth_filled("constr_eng_priv"))
  add("x_constr_bldg_priv", q_growth_filled("constr_bldg_priv"))
  add("x_capex",       q_growth_filled("capex_tot"))
  add("x_capex_eqp",   q_growth_filled("capex_eqp"))
  # data-centre equipment (D39): change in IMT equipment capex as a percentage of
  # last quarter's imports. Observed quarters only; never AR-filled.
  imt <- get_series(data, "capex_imt_eqp"); imp <- get_series(data, "imports_cvm")
  if (!is.null(imt) && !is.null(imp) && nrow(imt) > 1) {
    imt <- imt[order(imt$date), ]; q <- quarter_label(imt$date)[-1]
    impq <- stats::setNames(imp$value, quarter_label(imp$date))
    xi <- data.frame(quarter = q, g = 100 * diff(imt$value) / as.numeric(impq[vapply(q, shift_quarter, "", n = -1)]))
    add("x_imt", xi[!is.na(xi$g), ])
  }
  add("x_bop_cred",    q_growth_filled("bop_credits"))
  add("x_bop_deb",     q_growth_filled("bop_debits"))
  add("x_gfs_cons",    q_growth(get_series(data, "gfs_ggfce")))
  add("x_gfs_inv",     q_growth(get_series(data, "gfs_pubgfcf")))
  add("x_vacancies",   q_growth_filled("vacancies_aus"))

  # inventories: second difference of business-indicators inventories, scaled
  # by lagged GDP level (proxy for the national-accounts contribution).
  bi <- get_series(data, "busind_inv"); gdp <- get_series(data, "gdp_cvm")
  if (!is.null(bi) && !is.null(gdp) && nrow(bi) > 3) {
    bi <- bi[order(bi$date), ]
    d1 <- diff(bi$value); d2 <- diff(d1)
    qx <- quarter_label(bi$date[-(1:2)])
    gdpq <- stats::setNames(gdp$value, quarter_label(gdp$date))
    denom <- gdpq[vapply(qx, shift_quarter, "", n = -1)]
    xinv <- data.frame(quarter = qx, g = 100 * d2 / as.numeric(denom))
    xinv <- xinv[!is.na(xinv$g), ]
    # AR-fill to target quarter
    if (nrow(xinv) > 0) {
      lq <- xinv$quarter[nrow(xinv)]
      while (lq < target_q) {
        lq <- shift_quarter(lq, 1)
        xinv <- rbind(xinv, data.frame(quarter = lq, g = ar1_forecast(xinv$g[in_est_sample(xinv$quarter)], 1)))
      }
    }
    add("x_busind_inv", xinv)
  }

  # NAB: quarterly average level of conditions; quarterly change in cap util.
  nab <- data$nab
  if (!is.null(nab) && nrow(nab) > 0) {
    for (pair in list(c("NAB_CONDITIONS", "x_nab_cond"), c("NAB_CAPUTIL", "x_nab_capu"))) {
      s <- nab[nab$series_id == pair[1], c("date", "value")]
      if (nrow(s) >= 8) {
        s$quarter <- quarter_label(s$date)
        agg <- stats::aggregate(value ~ quarter, s, mean)
        agg <- agg[order(agg$quarter), ]
        if (pair[1] == "NAB_CAPUTIL") {
          if (nrow(agg) > 1)
            add(pair[2], data.frame(quarter = agg$quarter[-1], g = diff(agg$value)))
        } else {
          add(pair[2], data.frame(quarter = agg$quarter, g = agg$value))
        }
      }
    }
  }

  qf <- Reduce(function(a, b) merge(a, b, by = "quarter", all = TRUE), frames)
  qf <- qf[order(qf$quarter), ]
  # GFS Table 15 equals the national-accounts public aggregates (D26) but each
  # release holds only 13 quarters: splice published national-accounts growth in
  # behind it so bridges that use it have full history. For an unpublished
  # target quarter only the GFS value can be present.
  for (pr in list(c("x_gfs_cons", "g_pubcons"), c("x_gfs_inv", "g_pubinv"))) {
    if (!pr[2] %in% names(qf)) next
    if (!pr[1] %in% names(qf)) qf[[pr[1]]] <- NA_real_
    qf[[pr[1]]] <- ifelse(is.na(qf[[pr[1]]]), qf[[pr[2]]], qf[[pr[1]]])
  }
  qf
}

# ---- labour read -----------------------------------------------------------

#' GDP growth ~ hours growth + productivity trend.
labour_read <- function(data, target_q) {
  hours <- get_series(data, "hours_idx")
  gdp_g <- q_growth(get_series(data, "gdp_cvm"))
  if (is.null(hours) || nrow(gdp_g) < 12) return(NULL)

  months_obs <- sum(quarter_label(hours$date) == target_q)
  hq <- ragged_q_growth(hours, target_q)   # same ragged-edge rule as the bridges (D19)
  h_target <- hq$growth[hq$quarter == target_q]
  if (length(h_target) == 0) return(NULL)

  # GDP growth ~ a + b * hours growth, OLS over the last 60 published quarters
  # ex-2020-21. Quarterly hours are noisy (sick leave, holidays, survey
  # rotation), so b is well below 1 (~0.2); the old 1:1 mapping plus a
  # productivity trend passed all of that noise into the GDP read.
  names(hq) <- c("quarter", "g_h")
  joint <- merge(stats::setNames(gdp_g, c("quarter", "g_gdp")), hq, by = "quarter")
  joint <- joint[order(joint$quarter), ]
  joint <- joint[in_est_sample(joint$quarter) & stats::complete.cases(joint), ]
  joint <- utils::tail(joint, MAX_WINDOW_Q)
  fit <- stats::lm(g_gdp ~ g_h, joint)
  a <- stats::coef(fit)[[1]]; b <- stats::coef(fit)[[2]]
  if (!is.finite(b) || b < HOURS_BETA_MIN) {
    # floor binds: hold b at the minimum and re-estimate the intercept
    b <- HOURS_BETA_MIN
    a <- mean(joint$g_gdp - b * joint$g_h)
  }
  resid <- joint$g_gdp - a - b * joint$g_h
  prod_trend <- a   # intercept: GDP growth with zero hours growth

  # cyclical adjustment from NAB capacity utilisation when available: estimate
  # by OLS of the productivity residual on the change in cap util
  adj <- 0
  nab <- data$nab
  if (!is.null(nab) && any(nab$series_id == "NAB_CAPUTIL")) {
    cu <- nab[nab$series_id == "NAB_CAPUTIL", c("date", "value")]
    cu$quarter <- quarter_label(cu$date)
    cuq <- stats::aggregate(value ~ quarter, cu, mean)
    cuq <- cuq[order(cuq$quarter), ]
    if (nrow(cuq) > 13) {
      dcu <- data.frame(quarter = cuq$quarter[-1], dcu = diff(cuq$value))
      jj <- merge(data.frame(quarter = joint$quarter, r = resid), dcu, by = "quarter")
      if (nrow(jj) >= 12 && stats::sd(jj$dcu) > 0) {
        beta <- stats::coef(stats::lm(r ~ dcu, jj))[["dcu"]]
        dcu_t <- dcu$dcu[dcu$quarter == target_q]
        if (length(dcu_t) == 1 && is.finite(beta)) adj <- beta * dcu_t
      }
    }
  }

  list(estimate = a + b * h_target + adj,
       hours_growth = h_target, hours_beta = b, prod_trend = prod_trend, nab_adjust = adj,
       months_observed = months_obs)
}

# ---- expenditure read ------------------------------------------------------

BRIDGES <- list(
  hfce        = list(y = "g_hfce",    x = c("x_mhsi_real", "x_nab_cond")),
  # lagged building approvals dropped (D35): the bridge did better without them
  dwell       = list(y = "g_dwell",   x = c("x_constr_bldg")),
  otc         = list(y = "g_otc",     x = character(0)),
  # x_gfs_inv: second-hand asset transfers between business and government move
  # business and public investment in opposite directions (D27); enters on
  # release eve, when GFS is published
  businv      = list(y = "g_businv",  x = c("x_capex", "x_constr_eng", "x_nab_capu", "x_gfs_inv")),
  pubcons     = list(y = "g_pubcons", x = character(0), direct = "x_gfs_cons"),
  pubinv      = list(y = "g_pubinv",  x = character(0), direct = "x_gfs_inv"),
  exports     = list(y = "g_exports", x = c("x_bop_cred", "x_trade_cred")),
  imports     = list(y = "g_imports", x = c("x_bop_deb", "x_trade_deb")),
  # (a lagged-contribution term fitted well in-sample but worsened the real-time
  # backtest; see DECISIONS.md D27)
  inventories = list(y = "inv_c",     x = c("x_busind_inv")),
  discrepancy = list(y = "disc_c",    x = character(0))
)
MIN_BRIDGE_OBS <- 16
MAX_WINDOW_Q   <- 60

#' Estimate one bridge and predict the target quarter.
#' Returns list(pred, method, n_obs).
bridge_predict <- function(qf, spec, target_q, last_published_q) {
  y <- spec$y
  if (!y %in% names(qf)) return(list(pred = 0, method = "none", n = 0))
  # direct measure: GFS Table 15 is the national-accounts public aggregate itself
  if (!is.null(spec$direct) && spec$direct %in% names(qf)) {
    xd <- qf[[spec$direct]][qf$quarter == target_q]
    if (length(xd) == 1 && is.finite(xd)) return(list(pred = xd, method = "gfs (exact)", n = NA))
  }
  if (y == "disc_c" && DISC_METHOD != "ar1") {
    h <- qf[qf$quarter <= last_published_q & !is.na(qf[[y]]) & in_est_sample(qf$quarter), y]
    pred <- if (DISC_METHOD == "zero" || length(h) == 0) 0 else
      DISC_SHRINK * mean(utils::tail(h, DISC_WINDOW))
    return(list(pred = pred, method = paste("discrepancy:", DISC_METHOD), n = length(h)))
  }
  est <- qf[qf$quarter <= last_published_q & !is.na(qf[[y]]) &
              in_est_sample(qf$quarter), , drop = FALSE]
  est <- utils::tail(est, MAX_WINDOW_Q)
  xs <- intersect(spec$x, names(qf))
  xs <- xs[vapply(xs, function(v) {
    ok <- sum(!is.na(est[[v]]) & !is.na(est[[y]]))
    ok >= MIN_BRIDGE_OBS && !is.na(qf[[v]][qf$quarter == target_q][1])
  }, logical(1))]
  row_t <- qf[qf$quarter == target_q, , drop = FALSE]
  if (length(xs) > 0 && nrow(row_t) == 1) {
    dat <- est[, c(y, xs), drop = FALSE]
    dat <- dat[stats::complete.cases(dat), , drop = FALSE]
    if (nrow(dat) >= MIN_BRIDGE_OBS) {
      fml <- stats::as.formula(paste(y, "~", paste(xs, collapse = "+")))
      fit <- stats::lm(fml, dat)
      pred <- stats::predict(fit, newdata = row_t)
      if (is.finite(pred)) return(list(pred = as.numeric(pred),
                                       method = paste("bridge:", paste(xs, collapse = "+")),
                                       n = nrow(dat)))
    }
  }
  # AR fallback on the target series itself
  hist <- est[[y]]
  steps <- quarter_diff(target_q, last_published_q)
  pred <- utils::tail(ar1_forecast(hist, max(steps, 1)), 1)
  list(pred = pred, method = "ar1", n = sum(!is.na(hist)))
}

quarter_diff <- function(q2, q1) {
  y2 <- as.integer(substr(q2, 1, 4)); k2 <- as.integer(substr(q2, 6, 6))
  y1 <- as.integer(substr(q1, 1, 4)); k1 <- as.integer(substr(q1, 6, 6))
  (y2 - y1) * 4L + (k2 - k1)
}

#' Bottom-up expenditure read for one target quarter.
#' Update framework (D34, D39): every release updates its own component and, in
#' the same step, the expected value of an offsetting release that is not out yet.
#' Nothing is held back. Balance of Payments (GDP day - 1) is the last to land, so
#' until it does BoP debits for the target quarter are predicted from what is in:
#'  - Business Indicators inventories (GDP day - 2): imports go into stocks. Slope
#'    estimated by OLS on the estimation sample (t = 3.6).
#'  - Data-centre equipment capex (GDP day - 3 to - 6): the gear is imported. Slope
#'    fixed at DC_IMPORT_SHARE, from accounting; a fitted slope made things worse.
#' Each `x` has the series that must be in for the target quarter (`trigger`) and
#' optionally a fixed coefficient. Tested and left out: monthly goods trade and
#' monthly capital-goods imports as predictors of BoP debits, BoP credits on
#' inventories, GFS public investment on capex (R2 0.00), and holding early
#' partials back (ruled out by Andrew: the estimate must use every release).
ANTICIPATE <- list(
  list(missing = "bop_debits", y = "x_bop_deb", x = list(
    list(name = "x_busind_inv", trigger = "busind_inv"),
    list(name = "x_imt", trigger = "capex_imt_eqp", fixed = DC_IMPORT_SHARE)))
)
anticipate_counterparts <- function(qf, data, target_q, last_published_q) {
  has_q <- function(sk) { s <- get_series(data, sk); !is.null(s) && any(quarter_label(s$date) == target_q) }
  for (a in ANTICIPATE) {
    if (has_q(a$missing) || !a$y %in% names(qf)) next
    xs <- Filter(function(x) x$name %in% names(qf) && has_q(x$trigger), a$x)
    if (!length(xs)) next
    nm <- vapply(xs, function(x) x$name, "")
    est <- qf[qf$quarter <= last_published_q & in_est_sample(qf$quarter), c(a$y, nm)]
    est <- est[stats::complete.cases(est), ]
    new <- qf[qf$quarter == target_q, nm, drop = FALSE]
    if (nrow(est) < MIN_BRIDGE_OBS || nrow(new) != 1 || anyNA(new)) next
    # fixed-coefficient terms enter as an offset; the rest (and the intercept) by OLS
    off_est <- 0; off_new <- 0; free <- character(0)
    for (x in xs) {
      if (is.null(x$fixed)) { free <- c(free, x$name); next }
      off_est <- off_est + x$fixed * est[[x$name]]; off_new <- off_new + x$fixed * new[[x$name]]
    }
    est$.y <- est[[a$y]] - off_est
    fit <- stats::lm(stats::reformulate(if (length(free)) free else "1", ".y"), est)
    qf[qf$quarter == target_q, a$y] <- as.numeric(stats::predict(fit, new)) + off_new
  }
  qf
}

expenditure_read <- function(data, target_q, qf = NULL) {
  gdp <- get_series(data, "gdp_cvm")
  if (is.null(gdp) || nrow(gdp) < 20) return(NULL)
  last_pub <- quarter_label(max(gdp$date))
  if (is.null(qf)) {
    qf <- anticipate_counterparts(build_qframe(data, target_q), data, target_q, last_pub)
  }
  if (!"x_approvals" %in% names(qf)) qf$x_approvals <- NA_real_
  qf$x_approvals_l1 <- c(NA, qf$x_approvals[-nrow(qf)])
  qf$inv_c_l1 <- if ("inv_c" %in% names(qf)) c(NA, qf$inv_c[-nrow(qf)]) else NA_real_

  # weights: average CVM share of GDP over the last 4 published quarters
  wt <- function(level_key, negate = FALSE) {
    lv <- get_series(data, level_key)
    mm <- merge(lv, gdp, by = "date", suffixes = c("", "_gdp"))
    w <- mean(utils::tail(mm$value / mm$value_gdp, 4))
    if (negate) -w else w
  }

  comps <- list(); total <- 0
  for (cn in names(COMPONENTS)) {
    cc <- COMPONENTS[[cn]]
    bp <- bridge_predict(qf, BRIDGES[[cn]], target_q, last_pub)
    if (cc$mode == "level") {
      w <- wt(cc$level, isTRUE(cc$negate))
      contrib <- w * bp$pred
    } else {
      contrib <- bp$pred
      w <- NA_real_
    }
    comps[[cn]] <- data.frame(component = cn, label = cc$label, growth = bp$pred,
                              weight = w, contribution = contrib, method = bp$method)
    total <- total + contrib
  }
  comps <- bind_rows(comps)

  # bias correction: mean gap between actual GDP growth and the in-sample
  # bottom-up sum over the last 12 published quarters
  bias <- bottomup_bias(qf, data, last_pub)
  list(estimate = total + bias, raw_sum = total, bias = bias,
       components = comps, last_published = last_pub, qframe = qf)
}

bottomup_bias <- function(qf, data, last_pub, nq = 12) {
  gdp <- get_series(data, "gdp_cvm")
  need <- c("g_gdp", "g_hfce", "g_dwell", "g_otc", "g_businv", "g_pubcons",
            "g_pubinv", "g_exports", "g_imports", "inv_c", "disc_c")
  if (!all(need %in% names(qf))) return(0)
  est <- qf[qf$quarter <= last_pub & in_est_sample(qf$quarter), need]
  est <- utils::tail(est[stats::complete.cases(est), ], nq)
  if (nrow(est) < 4) return(0)
  gdpq <- stats::setNames(gdp$value, quarter_label(gdp$date))
  # recompute weights per quarter would be exact; constant recent weights are
  # close enough for a bias term
  w <- list()
  for (cn in names(COMPONENTS)) {
    cc <- COMPONENTS[[cn]]
    if (cc$mode != "level") next
    lv <- get_series(data, cc$level)
    mm <- merge(lv, gdp, by = "date", suffixes = c("", "_gdp"))
    w[[cn]] <- mean(utils::tail(mm$value / mm$value_gdp, 4)) * (if (isTRUE(cc$negate)) -1 else 1)
  }
  bottomup <- with(est, w$hfce * g_hfce + w$dwell * g_dwell + w$otc * g_otc +
                   w$businv * g_businv + w$pubcons * g_pubcons + w$pubinv * g_pubinv +
                   w$exports * g_exports + w$imports * g_imports + inv_c + disc_c)
  mean(est$g_gdp - bottomup)
}

# ---- blend -----------------------------------------------------------------

#' Blend weights on the reads (labour, expenditure, rba, production) at a given
#' number of days to the GDP release (D28, D30). The national-accounts weight
#' follows EXP_WEIGHT_PRIOR, floored at WEIGHT_FLOOR; when the production read
#' is active it is split equally between GDP(E) and GDP(P), each floored. Labour
#' and RBA share the rest in their backtest ratio (data/blend_weights.csv), each
#' floored.
blend_weights <- function(days_to_release, production_active = FALSE,
                          weights_path = PATHS$weights) {
  # Release-eve rule (D33) only when the production read is there to take its 40%.
  # Without it, fall through to the ordinary weights: giving its share to the
  # expenditure read scored 0.34 in the backtest against 0.20.
  if (days_to_release <= 1 && production_active)
    return(RELEASE_EVE_WEIGHTS[c("labour", "expenditure", "rba", "production")])
  fl <- WEIGHT_FLOOR; cap <- WEIGHT_CAP
  pr <- EXP_WEIGHT_PRIOR[order(EXP_WEIGHT_PRIOR$days_to_release), ]
  we <- min(cap, max(fl, stats::approx(pr$days_to_release, pr$w_expenditure,
                                       xout = days_to_release, rule = 2)$y))
  wp <- 0
  if (production_active) { we <- max(fl, we / 2); wp <- we }
  ratio_l <- 0.45
  if (file.exists(weights_path)) {
    w <- utils::read.csv(weights_path)
    r <- if ("ratio_labour" %in% names(w)) w$ratio_labour else
      if (all(c("w_labour", "w_rba") %in% names(w))) w$w_labour / (w$w_labour + w$w_rba) else NULL
    if (nrow(w) >= 2 && !is.null(r))
      ratio_l <- stats::approx(w$days_to_release, r, xout = days_to_release, rule = 2)$y
  }
  rest <- 1 - we - wp
  # labour and RBA each within [floor, cap]
  wl <- min(max(rest * ratio_l, fl, rest - cap), rest - fl, cap)
  c(labour = wl, expenditure = we, rba = rest - wl, production = wp)
}

#' Back-compatible scalar: weight on the labour read.
blend_weight <- function(days_to_release, weights_path = PATHS$weights) {
  blend_weights(days_to_release, FALSE, weights_path)[["labour"]]
}

#' Uncertainty band (+/- pp, 80%) by days to release, from backtest summary.
uncertainty_band <- function(days_to_release, summary_path = PATHS$backtest) {
  if (file.exists(summary_path)) {
    s <- utils::read.csv(summary_path)
    s <- s[s$model == "blend", ]
    if (nrow(s) >= 2) {
      rmse <- stats::approx(s$days_to_release, s$rmse, xout = days_to_release,
                            rule = 2)$y
      return(1.28 * rmse)
    }
  }
  0.25 + 0.35 * pmin(1, days_to_release / 120)
}

#' Full nowcast for one target quarter. The single function the attribution
#' engine calls: deterministic in (data, target_q, asof).
nowcast_quarter <- function(data, target_q, asof) {
  rel_date <- gdp_release_date(target_q)
  dtr <- as.numeric(rel_date - asof)
  lab <- labour_read(data, target_q)
  exp <- expenditure_read(data, target_q)
  rba <- tryCatch(rba_read(data, target_q), error = function(e) NULL)
  if (is.null(exp) && is.null(lab)) return(NULL)
  # production read only once its partial (Business Indicators sales) covers
  # the target quarter; before that it is AR fills and is not used (D30)
  bs <- data$bisales
  p_active <- !is.null(bs) && nrow(bs) > 0 && any(quarter_label(bs$date) == target_q)
  prod <- if (p_active) tryCatch(production_read(data, target_q, qf = exp$qframe),
                                 error = function(e) NULL) else NULL
  wv <- blend_weights(dtr, production_active = !is.null(prod))
  est <- c(labour = lab$estimate %||% NA_real_, expenditure = exp$estimate %||% NA_real_,
           rba = rba$estimate %||% NA_real_, production = prod$estimate %||% NA_real_)
  wv[is.na(est)] <- 0
  wv <- wv / sum(wv)          # renormalise over the reads available
  blend <- sum(wv * ifelse(is.na(est), 0, est))
  w <- wv[["labour"]]
  months_obs <- lab$months_observed %||% 0
  band <- uncertainty_band(dtr)
  list(target_quarter = target_q, asof = asof,
       blend = blend, labour = lab$estimate %||% NA_real_,
       expenditure = exp$estimate %||% NA_real_,
       rba = rba$estimate %||% NA_real_, rba_smp = if (is.null(rba)) NA else format(rba$smp),
       production = prod$estimate %||% NA_real_,
       w_labour = w, w_expenditure = wv[["expenditure"]], w_rba = wv[["rba"]],
       w_production = wv[["production"]], days_to_release = dtr, release_date = rel_date,
       band = band,
       model_only = months_obs == 0 && asof <= quarter_end(target_q),
       months_observed = months_obs,
       labour_detail = lab, exp_detail = exp)
}
