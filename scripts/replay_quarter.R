#!/usr/bin/env Rscript
# Pseudo-real-time replay of one target quarter under the current models
# (DECISIONS.md D25).
#
# Wipes the quarter's rows from nowcast_history.csv and release_impacts.csv, then
# replays every weekday from FROM to TO:
#   * Data for day d: the latest vintage cut back with truncate_asof(), i.e. the
#     same publication-lag rules as the backtest (national accounts on their
#     scheduled dates, other sources at period end + typical lag, SMPs a week
#     into their month). No revisions are undone.
#   * A history row is written on the first day, the last day, and each day a release lands;
#     each day's change is attributed to the releases that landed that day.
#   * Rows are flagged reconstructed = TRUE, except the last day if it is the
#     latest vintage's own run date: that row uses the full live vintage.
#
# Usage: Rscript scripts/replay_quarter.R 2026Q4 2026-10-01 2026-12-21

setwd(Sys.getenv("AUSNOW_ROOT", "."))
for (f in list.files("R", pattern = "\\.R$", full.names = TRUE)) source(f)
suppressMessages(library(dplyr))

args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 3)
TQ <- args[1]; FROM <- as.Date(args[2]); TO <- as.Date(args[3])

vdir <- utils::tail(sort(list.dirs(PATHS$vintages, recursive = FALSE)), 1)
base <- load_vintage(vdir)
base$data$rba_smp <- fetch_rba_smp(scrape = FALSE)
live_date <- as.Date(basename(vdir))
log_msg("Replaying %s from %s to %s on vintage %s", TQ, FROM, TO, basename(vdir))

# ---- wipe the quarter ------------------------------------------------------
h <- utils::read.csv(PATHS$history, colClasses = "character")
utils::write.csv(h[h$target_quarter != TQ, , drop = FALSE], PATHS$history, row.names = FALSE)
im <- utils::read.csv(PATHS$impacts, colClasses = "character")
utils::write.csv(im[im$target_quarter != TQ, , drop = FALSE], PATHS$impacts, row.names = FALSE)
log_msg("Removed %d history rows and %d impact rows for %s",
        sum(h$target_quarter == TQ), sum(im$target_quarter == TQ), TQ)

asof <- function(d) {
  if (d >= live_date) return(list(data = base$data))
  list(data = truncate_asof(base$data, d))
}

days <- seq(FROM, TO, by = "day")
days <- days[!format(days, "%u") %in% c("6", "7")]
prev <- NULL
n <- 0
for (i in seq_along(days)) {
  d <- days[i]
  cur <- asof(d)
  releases <- if (is.null(prev)) NULL else detect_releases(cur, prev)
  no_news <- !is.null(releases) && nrow(releases) == 0 || (!is.null(prev) && is.null(releases))
  if (no_news && d != utils::tail(days, 1)) next
  if (no_news) releases <- NULL
  att <- attribute_releases(cur, if (no_news) NULL else prev, releases, TQ, d)
  nc <- att$final
  if (is.null(nc)) { log_msg("WARN %s: no nowcast", d); prev <- cur; next }
  rec <- !(d >= live_date)
  upsert_csv(PATHS$history, history_row(nc, d, reconstructed = rec),
             key_cols = c("run_date", "target_quarter"))
  if (!is.null(att$rows) && nrow(att$rows) > 0) {
    keep <- att$rows[abs(att$rows$impact_pp) >= 0.0005 |
                     att$rows$source_key == "natacc", , drop = FALSE]
    if (nrow(keep) > 0) {
      keep$reconstructed <- rec
      upsert_csv(PATHS$impacts, keep, key_cols = c("run_date", "source_key", "target_quarter"))
    }
  }
  n <- n + 1
  log_msg("%s: blend %.2f (L %.2f / E %.2f / RBA %.2f) %s", d, nc$blend, nc$labour,
          nc$expenditure, nc$rba, if (is.null(releases)) "start" else paste(releases$key, collapse = ","))
  prev <- cur
}

# Persist the replayed state of the last weekday before the live vintage, so a
# rerun on the live date diffs against it (load_prev_vintage takes the latest
# snapshot strictly before the run date) instead of an older, pre-change vintage.
pre <- utils::tail(days[days < live_date], 1)
if (length(pre) == 1) {
  st <- asof(pre)
  st$status <- data.frame(key = names(st$data), ok = TRUE, stale = FALSE,
                          note = "replayed by scripts/replay_quarter.R (DECISIONS.md D25)",
                          latest = as.Date(vapply(st$data, function(df) format(max(df$date)), "")))
  save_vintage(st, pre)
  log_msg("Saved replayed state as vintage %s", pre)
}

h <- utils::read.csv(PATHS$history, colClasses = "character")
h <- h[order(h$run_date, h$target_quarter), ]
utils::write.csv(h, PATHS$history, row.names = FALSE)
build_site(TO, base)
log_msg("Replay complete: %d rows for %s", n, TQ)
