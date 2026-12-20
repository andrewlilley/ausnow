# Read an ABS time-series workbook (as downloaded from abs.gov.au) into the
# pipeline's source format: data.frame(series_id, series, date, value),
# seasonally adjusted series only by default. Used to seed sources offline
# (backtest, replay); live runs fetch through readabs.
read_abs_xlsx <- function(path, types = "Seasonally Adjusted") {
  sheets <- grep("^Data", readxl::excel_sheets(path), value = TRUE)
  out <- list()
  for (sh in sheets) {
    x <- as.matrix(suppressMessages(readxl::read_excel(path, sheet = sh, col_names = FALSE,
                                                       .name_repair = "minimal")))
    if (nrow(x) < 11) next
    dates <- as.Date(suppressWarnings(as.numeric(x[11:nrow(x), 1])), origin = "1899-12-30")
    for (j in 2:ncol(x)) {
      if (!x[3, j] %in% types) next
      v <- suppressWarnings(as.numeric(x[11:nrow(x), j]))
      ok <- !is.na(v) & !is.na(dates)
      out[[length(out) + 1]] <- data.frame(series_id = x[10, j], series = x[1, j],
                                           date = dates[ok], value = v[ok])
    }
  }
  do.call(rbind, out)
}
