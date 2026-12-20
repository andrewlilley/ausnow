# Production read: GDP(P) nowcast from industry gross value added (DECISIONS.md D29).
#
# GDP(P) = sum of industry GVA (chain volume, SA) + ownership of dwellings + taxes
# less subsidies on products (+ statistical discrepancy (P), taken as zero beyond
# the bias term). Each industry's q/q growth is bridged on its partial:
#   * Business Indicators sales by industry (chain volume, SA; out two days
#     before GDP), AR-filled until then;
#   * plus construction work done for construction, real household spending
#     (MHSI) for retail, and export volumes (BoP) for mining;
#   * industries without a partial (agriculture, public administration,
#     education, health, ownership of dwellings, taxes) fall back to AR(1).
# Contributions use each industry's share of GDP over the last four published
# quarters; a bias term (mean gap to headline GDP growth over the last 12
# in-sample quarters) absorbs the average discrepancy and chain-volume
# non-additivity, as in the expenditure read.

PROD_INDUSTRIES <- list(
  agri      = list(label = "Agriculture",            gva = "A2716160J"),
  mining    = list(label = "Mining",                 gva = "A2716163R", bi = "A3538807V", x = "x_bop_cred"),
  manuf     = list(label = "Manufacturing",          gva = "A2716166W", bi = "A3538810J"),
  util      = list(label = "Utilities",              gva = "A2716175X", bi = "A3538813R"),
  constr    = list(label = "Construction",           gva = "A2716179J", bi = "A3538816W",
                   x = c("x_constr_bldg", "x_constr_eng")),
  wholesale = list(label = "Wholesale trade",        gva = "A2716180T", bi = "A3538819C"),
  retail    = list(label = "Retail trade",           gva = "A2716181V", bi = "A3538822T", x = "x_mhsi_real"),
  accom     = list(label = "Accommodation and food", gva = "A2716182W", bi = "A3538825X"),
  transport = list(label = "Transport",              gva = "A2716183X", bi = "A3538828F"),
  info      = list(label = "Information media",      gva = "A2716188K", bi = "A3538831V"),
  finance   = list(label = "Finance and insurance",  gva = "A2716189L", bi = "A3538834A"),
  rental    = list(label = "Rental and real estate", gva = "A2716190W", bi = "A3538837J"),
  prof      = list(label = "Professional services",  gva = "A2716191X", bi = "A3538840W"),
  admin     = list(label = "Administrative services", gva = "A2716585R", bi = "A3538843C"),
  pubadmin  = list(label = "Public administration",  gva = "A2716192A"),
  educ      = list(label = "Education",              gva = "A2716193C"),
  health    = list(label = "Health care",            gva = "A2716194F"),
  arts      = list(label = "Arts and recreation",    gva = "A2716195J", bi = "A3538846K"),
  other     = list(label = "Other services",         gva = "A2716196K", bi = "A3538849T"),
  dwellings = list(label = "Ownership of dwellings", gva = "A2529209F"),
  taxes     = list(label = "Taxes less subsidies on products", gva = "A2323353V")
)

#' One series from a source by ABS series id, as data.frame(date, value).
get_by_id <- function(data, key, id) {
  df <- data[[key]]
  if (is.null(df)) return(NULL)
  out <- df[df$series_id == id & !is.na(df$value), c("date", "value")]
  if (nrow(out) == 0) return(NULL)
  out <- out[order(out$date), ]
  out[!duplicated(out$date), ]
}

#' Quarterly growth, AR(1)-filled through target_q (estimation sample only).
q_growth_fill_to <- function(df, target_q) {
  qg <- q_growth(df)
  if (nrow(qg) == 0) return(qg)
  last_q <- qg$quarter[nrow(qg)]
  while (last_q < target_q) {
    last_q <- shift_quarter(last_q, 1)
    qg <- rbind(qg, data.frame(quarter = last_q,
                               g = ar1_forecast(qg$g[in_est_sample(qg$quarter)], 1)))
  }
  qg
}

#' Bottom-up production read for one target quarter.
production_read <- function(data, target_q, qf = NULL) {
  gdp <- get_series(data, "gdp_cvm")
  if (is.null(gdp) || nrow(gdp) < 20 || is.null(data$gva)) return(NULL)
  last_pub <- quarter_label(max(gdp$date))
  if (is.null(qf)) qf <- build_qframe(data, target_q)
  gdpq <- stats::setNames(gdp$value, quarter_label(gdp$date))

  comps <- list(); total <- 0; hist_contrib <- NULL
  for (k in names(PROD_INDUSTRIES)) {
    ind <- PROD_INDUSTRIES[[k]]
    lv <- get_by_id(data, "gva", ind$gva)
    if (is.null(lv) || nrow(lv) < 20) next
    y <- paste0("gva_", k)
    f <- stats::setNames(q_growth(lv), c("quarter", y))
    if (!is.null(ind$bi)) {
      b <- get_by_id(data, "bisales", ind$bi)
      if (!is.null(b) && nrow(b) > 8)
        f <- merge(f, stats::setNames(q_growth_fill_to(b, target_q), c("quarter", paste0("xbi_", k))),
                   by = "quarter", all = TRUE)
    }
    xs <- c(if (!is.null(ind$bi)) paste0("xbi_", k), ind$x)
    keep <- intersect(c("quarter", ind$x), names(qf))
    f <- merge(f, qf[, keep, drop = FALSE], by = "quarter", all = TRUE)
    bp <- bridge_predict(f, list(y = y, x = xs), target_q, last_pub)
    # weight: average share of GDP over the last 4 published quarters
    lq <- stats::setNames(lv$value, quarter_label(lv$date))
    qs <- utils::tail(intersect(names(lq), names(gdpq)), 4)
    w <- mean(lq[qs] / gdpq[qs])
    contrib <- w * bp$pred
    comps[[k]] <- data.frame(component = k, label = ind$label, growth = bp$pred, weight = w,
                             contribution = contrib, method = bp$method)
    total <- total + contrib
    # in-sample contributions for the bias term
    hc <- data.frame(quarter = f$quarter, c = w * f[[y]])
    hist_contrib <- if (is.null(hist_contrib)) stats::setNames(hc, c("quarter", k)) else
      merge(hist_contrib, stats::setNames(hc, c("quarter", k)), by = "quarter", all = TRUE)
  }
  if (length(comps) == 0) return(NULL)
  comps <- dplyr::bind_rows(comps)

  # bias: mean gap between headline GDP growth and the bottom-up sum, last 12
  # published in-sample quarters
  bias <- 0
  gg <- q_growth(gdp)
  h <- merge(hist_contrib, stats::setNames(gg, c("quarter", "g_gdp")), by = "quarter")
  h <- h[h$quarter <= last_pub & in_est_sample(h$quarter), ]
  h <- utils::tail(h[stats::complete.cases(h), ], 12)
  if (nrow(h) >= 4) bias <- mean(h$g_gdp - rowSums(h[, setdiff(names(h), c("quarter", "g_gdp")), drop = FALSE]))

  list(estimate = total + bias, raw_sum = total, bias = bias, components = comps,
       last_published = last_pub)
}
