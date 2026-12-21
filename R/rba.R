# RBA read: the latest Statement on Monetary Policy GDP forecast, expressed as a
# quarterly rate for the target quarter (DECISIONS.md D24).
#
# Read = one quarter of the SMP's year-ended GDP growth for the year that starts
# with the target quarter, i.e. growth through the four quarters to target + 3.
# The SMP gives June and December points; quarters in between are interpolated
# linearly. Realised quarters are deliberately not used to back out a remainder:
# the read is the RBA's view of trend growth over the coming year.

RBA_SMP_CSV <- "data/manual/rba/smp_gdp_year_ended.csv"
RBA_SMP_LAG_DAYS <- 7   # forecast_date is the 1st of the SMP month; release ~first week
RBA_SMP_PREFIX <- "RBA_GDP_YE_"
# Year-ended forecast used: growth over the four quarters ending this many
# quarters after the target (3 = the year that starts with the target quarter).
RBA_YE_AHEAD_Q <- 2

#' Fetch: stored SMP history plus the latest SMP scraped by readrba. A new SMP is
#' appended to the stored file so the history persists in the repo.
fetch_rba_smp <- function(path = RBA_SMP_CSV, scrape = TRUE) {
  hist <- utils::read.csv(path, stringsAsFactors = FALSE)
  hist$forecast_date <- as.Date(hist$forecast_date)
  hist$date <- as.Date(hist$date)
  hist <- hist[!is.na(hist$forecast_date) & !is.na(hist$date) & !is.na(hist$value), ]
  latest <- if (!scrape) NULL else tryCatch({
    f <- readrba::rba_forecasts(refresh = TRUE, all_or_latest = "latest")
    f <- f[which(f$series == "gdp_change"), c("forecast_date", "date", "value")]
    f$forecast_date <- as.Date(f$forecast_date); f$date <- as.Date(f$date)
    f[!is.na(f$forecast_date) & !is.na(f$date) & !is.na(f$value), ]
  }, error = function(e) {
    log_msg("WARN rba_smp: readrba scrape failed (%s); using stored history",
            substr(conditionMessage(e), 1, 80))
    NULL
  })
  if (!is.null(latest) && nrow(latest) > 0 &&
      !max(latest$forecast_date) %in% hist$forecast_date) {
    latest <- latest[latest$forecast_date == max(latest$forecast_date), ]
    latest$source <- "readrba scrape"
    hist <- rbind(hist, latest[, names(hist)])
    hist <- hist[order(hist$forecast_date, hist$date), ]
    utils::write.csv(hist, path, row.names = FALSE)
    log_msg("rba_smp: appended SMP of %s", format(max(latest$forecast_date)))
  }
  data.frame(series_id = paste0(RBA_SMP_PREFIX, format(hist$forecast_date)),
             series = "RBA SMP forecast: GDP, year-ended growth",
             date = hist$date, value = hist$value)
}

#' SMP forecast date of each row (encoded in series_id).
rba_forecast_date <- function(df) as.Date(sub(paste0("^", RBA_SMP_PREFIX), "", df$series_id))

#' Quarterly GDP growth (%) for target_q implied by the latest SMP in `data`.
rba_read <- function(data, target_q) {
  df <- data$rba_smp
  if (is.null(df) || nrow(df) == 0) return(NULL)
  fd <- rba_forecast_date(df)
  if (all(is.na(fd))) return(NULL)
  smp <- max(fd, na.rm = TRUE)
  pts <- df[which(fd == smp & !is.na(df$value)), c("date", "value")]
  if (nrow(pts) < 2) return(NULL)
  end_q <- shift_quarter(target_q, RBA_YE_AHEAD_Q)
  idx <- function(q) as.integer(substr(q, 1, 4)) * 4L + as.integer(substr(q, 6, 6))
  x <- idx(quarter_label(pts$date)); o <- order(x)
  ye <- stats::approx(x[o], pts$value[o], xout = idx(end_q), rule = 2)$y
  list(estimate = ye / 4, smp = smp, year_ended = ye, year_to = end_q)
}
