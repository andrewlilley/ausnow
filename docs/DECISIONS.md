# Decision log

Format: issue / options / decision / consequence / reversible? / severity.

---

**D1. Vintage snapshot format: rds, not parquet.**
Options: parquet (arrow) vs rds. The runner has no `arrow` installed and arrow adds a
heavy compiled dependency to CI. rds is native, stable, and snapshots are only read by
this R pipeline. Consequence: snapshots not directly readable outside R (CSV state
files remain the public interface). Reversible: yes, trivially. **LOW**

**D2. LFS access path.** `read_abs("6202.0", tables=...)` fails through the Time
Series Directory for several 6202 tables on readabs 0.4.30 (table renumbering), but
table 17 (hours) works and `read_abs_series()` works for employment/participation.
Decision: hours via table 17, employment/participation via direct series IDs.
Consequence: if the ABS renumbers again, the fetch degrades gracefully (stale flag)
rather than failing. Reversible: yes. **LOW**

**D3. Payroll jobs excluded.** The weekly-payroll-jobs-and-wages catalogue no longer
exists on the ABS website (verified 2026-06-10: `get_available_files` returns "No
matching catalogue", no SDMX dataflow). The publication has been discontinued.
Hours worked from the LFS carries the same signal for the labour read. Reversible:
yes, add back if the ABS revives an admin-data jobs indicator. **LOW**

**D4. MHSI is current-price only.** The Monthly Household Spending Indicator has no
volume measure. Decision: deflate the monthly MHSI by the monthly all-groups CPI to
get a real-spending proxy for the household consumption bridge, and let the bridge
regression absorb residual deflator mismatch. Consequence: deflator noise in the
consumption bridge, visible in backtest RMSE. Reversible: yes. **MEDIUM**

**D5. Monthly trade is nominal and goods-only.** The monthly 5368.0 release covers
goods on a current-price basis; volumes and services arrive only with the quarterly
BoP in partials week. Decision: bridge real export/import growth on nominal goods
growth early in the cycle (commodity-price noise accepted), switch weight to BoP CVM
when published. The backtest quantifies how much the nominal bridge helps vs an AR
fill. Reversible: yes. **MEDIUM**

**D6. Public demand bridge.** GFS quarterly (5519.0.55.001) is a data cube whose
filename changes each quarter. Decision: discover the cube via `get_available_files`
each run and parse by header matching; GFS lands one day before GDP so its main role
is the final partials-week update; before that public components are AR-filled.
Consequence: small accuracy gain limited to the last two days of the cycle.
Reversible: yes. **LOW**

**D7. Building approvals counts only.** The 2025 revamp of 8731.0 dropped value
series from the time-series tables; counts of dwellings approved remain. Decision:
use total dwellings approved (lagged) plus quarterly building work done for the
dwelling investment bridge. **LOW**

**D8. Pseudo-real-time backtest uses current vintages.** True historical vintages for
most ABS monthly indicators are not freely available. The backtest reconstructs the
data *availability pattern* (what had been published by each pseudo run date, using
each series' publication lag) but uses final/current values, which flatters bridge
fits somewhat relative to genuine real-time operation. Logged honestly in
methodology.md. Not reversible without a vintage archive (which this system now
builds going forward). **MEDIUM**

**D9. Survey exclusions.** Westpac–MI consumer sentiment and S&P Global PMIs are not
machine-readable from a stable free URL without credentials/scraping fragile press
pages. Excluded under the free/headless rule; NAB enters via the sanctioned manual
drop folder. Reversible: yes. **LOW**

**D10. Charting library: ECharts via CDN.** Options: Chart.js (light, weaker
financial defaults), Plotly (heavy ~3.5 MB), ECharts (~1 MB, good mobile + hover).
Decision: ECharts 5 from jsDelivr CDN, single self-contained `index.html`, data
inlined as JSON at build time so the page works with no server and no CORS issues.
Reversible: yes. **LOW**

**D11. Quarterly state files keyed by (run_date, target_quarter).** Idempotency rule:
a re-run on the same date for the same target replaces (not appends) that key in
`nowcast_history.csv`; `release_impacts.csv` is keyed by (publication_date, release,
target_quarter) likewise. Consequence: same-day re-runs are clean no-ops unless new
data arrived. **LOW**

**D12. Company profits excluded from bridges** (weak marginal GDP(E) predictor;
inventories are the partials-week signal from 5676.0). RBA cash rate and credit kept
as cheap candidate regressors and dropped in backtest if they don't earn their keep.
**LOW**

**D13. Two-pillar blend, weights by days-until-release.** Blend weight on the labour
read estimated on a logistic decay in days-until-GDP-release, fit on backtest errors
(inverse-MSE weighting smoothed across the cycle), floored at 0.05/capped at 0.95 to
avoid degenerate corner solutions in small samples. Published in methodology.md.
**MEDIUM**

**D14. GitHub cron at 02:05 UTC weekdays.** 11:30 Sydney is 01:30 UTC in winter
(AEST) and 00:30 UTC in summer (AEDT); 02:05 UTC is safely after the release window
year-round, allowing for GitHub's cron jitter. Plus `workflow_dispatch` and a push
trigger on `data/manual/nab/**`. **LOW**

**D15. Monthly CPI deflator splice.** The new complete monthly CPI (6401.0) starts
April 2024; the discontinued Monthly CPI Indicator (6484.0) covers Sep 2017 –
Sep 2025 and remains downloadable. The MHSI deflator ratio-splices the two at their
overlap. If 6484.0 ever disappears from the ABS site, the fetch degrades gracefully
and the bridge runs on a shorter deflated sample. **LOW**

**D16. Empty NAB folder is a normal state, not a fetch failure.** The drop folder
being empty produces an "ok" status with a "model runs without NAB" note and the
site's awaiting-file chip — never a stale-data warning or a degraded heartbeat.
**LOW**

**D17. Backtest runtime.** Full pseudo-real-time backtest (41 quarters x 10 cycle
points, all bridges re-estimated each time) takes ~1-1.5 h single-threaded. It is a
manual/occasional job (`scripts/backtest.R`), not part of the daily pipeline, so
clarity was preferred over speed. **LOW**

**D18. Vintage retention.** A daily snapshot is ~0.7 MB; unpruned that is ~180 MB a
year of repo growth. The pipeline keeps all daily vintages for 90 days, then thins
to the first vintage of each month. Nothing user-facing is lost — every nowcast and
attribution lives in the CSVs; old snapshots only serve future real-time backtests,
where monthly granularity is an acceptable compromise. Reversible: yes. **LOW**

**D19. Ragged-edge shrinkage for monthly bridge regressors.** First backtest pass
showed the expenditure read's RMSE spiking to ~2.2 pp in the d=90-45 window (1-2
months of the target quarter observed) and recovering to ~0.8 once all three months
were in: the AR month-fill propagates single-month noise (worst for nominal goods
trade) into the quarterly aggregate while bridge coefficients, estimated on complete
quarters, over-react to it. Fix: shrink the partial-quarter regressor toward the
no-in-quarter-data model fill in proportion to the unobserved share
(x = fill + (months_observed/3) x (partial - fill)). A state-space filter would be
the textbook treatment; linear shrinkage keeps the system transparent. Verified by
backtest re-run. **MEDIUM**

**D20. Fail loudly when every fetch fails.** From 16 Nov 2026 `ubuntu-latest` moved
to 26.04 and the cached R library (built for 24.04) stopped loading `xml2`, so every
remote fetch failed. D16-style degradation substituted the previous vintage for each
source, the diff found nothing, and five weeks of runs logged "no news" with exit 0.
Fix: pin `ubuntu-24.04`, key the package cache on `ImageOS`, `loadNamespace()` every
package at install, and stop the job when no remote source fetched. Partial
staleness is now recorded as `no-news-degraded`. **HIGH**

**D21. Backfill of the 16 Nov – 18 Dec 2026 gap.** `scripts/backfill_gap.R` replays
each weekday from the 21 Dec vintage, cut back to the periods published by that day
using the real release dates (`data/backfill/release_dates_2026-11_gap.csv`).
Assumption: no revisions after first publication, except employment/UR, which come
from the real LFS Table 1 vintages. Hours worked (not in Table 1) use the
no-revisions cut. Rows carry `reconstructed = TRUE` and the site draws them dotted.
The live 21 Dec run's lumped attribution was recomputed against the last
reconstructed state (no remaining releases, so no rows). `final_errors.csv` keeps
2026Q3 scored against the last live run (5 Nov), because a reconstructed run is
not a real-time forecast. Reversible: yes (revert the commit). **MEDIUM**

**D22. Estimation and evaluation from 2022; three fixes to the reads.** The backtest
blend did worse than the historical mean (RMSE 0.6–0.9 pp vs 0.31 on 2022+ targets),
and errors rose as partials arrived. Causes: (1) the CPI splice only rescaled the
discontinued Monthly CPI Indicator onto the new monthly CPI with ≥3 months of
overlap; with 1–2 months the deflator fell 21% in a month and real MHSI jumped, so
2024Q2 HFCE was read at +16.6% (expenditure read +8.8%). Now any overlap rescales.
(2) Every estimation window (bridges, bias term, productivity, AR fills, AR(1) and
mean benchmarks) included 2020–21; the HFCE ~ real MHSI slope was 0.91 with those
quarters and 0.36 without, so 2022 consumption was read roughly double. 2020Q1–2021Q4
are now excluded everywhere (`EST_EXCLUDE_Q`). (3) The labour read mapped hours 1:1
into GDP; ex-COVID the slope is ≈0.2 (R² 0.06), so it is now estimated. Blend weights
and the RMSEs behind the 80% intervals are estimated on targets from 2022Q1
(`EVAL_START_Q`). Result on 2022+ targets: blend RMSE 0.25–0.31 pp (from 0.60–0.91),
interval ≈ ±0.35 pp (from ≈ ±1.0). Also vectorised `truncate_asof` (identical output,
backtest ~40x faster). Open: the blend still only matches the historical mean (0.27);
remaining one-day-out error is inventories, discrepancy and public demand (GFS
history too short for the bridge, so it falls back to AR). Reversible: yes. **HIGH**

**D23. Floor of 0.16 on the hours slope; manual force input.** The OLS slope of q/q
GDP on q/q hours over the 60-quarter ex-2020-21 window is ~0.05. Set a minimum of
0.16 (`HOURS_BETA_MIN`, Andrew's call; 0.16 is the 2022+ OLS slope). When the floor
binds, the intercept is re-estimated with b held at 0.16. Backtest on 2022+ targets:
blend RMSE 0.24-0.32 pp (vs 0.25-0.31 unfloored). Added a `force` input to the
workflow (sets `AUSNOW_FORCE`) to recompute after a model change on a no-news day.
Reversible: yes. **LOW**

**D24. Third read: the RBA SMP forecast.** The model-only opening read sat at
the 2010s average (≈0.8% under the old models, ≈0.65% after D22), well above recent
growth. Andrew's call: weight the RBA forecast. The RBA read is a quarter of the
latest SMP year-ended GDP forecast for the four quarters starting with the target
quarter (June/December points, linear in between) — deliberately not backed out
from realised quarters. Weights are now three-way inverse-MSE by cycle position.
Backtest on 2022+ targets: RBA read RMSE ≈0.22 pp at every horizon; blend 0.19–0.24
(from 0.24–0.32), now below the historical-mean benchmark (0.27) for the first time.
Weights ≈ labour 0.3 / expenditure 0.1–0.2 / RBA 0.5–0.57. Caveat: SMP vintages
before Aug 2025 come from readrba's bundle; later ones were transcribed from the
RBA forecast tables. Reversible: yes. **MEDIUM**

**D25. Estimation sample 2015Q1–latest ex 2020–21; Q4 2026 replayed.** Andrew's
call: every estimation window (bridges, labour regression, bias term, AR fills,
benchmarks) now starts at 2015Q1 (`EST_START_Q`), still excluding 2020–21. The
labour intercept falls from 0.52 to 0.46 (the 2010–14 mining-boom years had pulled
it up). Backtest on 2022+ targets: blend 0.18–0.22 pp (from 0.19–0.24); labour read
0.24–0.29; weights ≈ labour 0.35–0.40 / expenditure 0.12–0.18 / RBA 0.45–0.51.
Because the models changed so much mid-quarter, every 2026Q4 row in
nowcast_history.csv and release_impacts.csv was deleted and rebuilt by
`scripts/replay_quarter.R`: each weekday 1 Oct – 21 Dec replays the 21 Dec vintage
cut back with `truncate_asof()` (the backtest's publication-lag rules, not actual
release dates, so a release can land a few days early or late), and rows are flagged
reconstructed except the live 21 Dec run. The Q4 path now runs 0.47 → 0.43, against
0.84 → 0.07 under the old models. Reversible: yes. **MEDIUM**

**D26. Public demand from GFS Table 15; release-week timing; discrepancy split.**
GFS Table 15 (general government final consumption; total public GFCF; SA, CVM)
equals the national-accounts public consumption and public GFCF to the dollar
(checked 2023Q3–2026Q3) and is published the day before GDP. The parser now reads
those two rows (it had summed them and never had enough history to bridge), and
pubcons/pubinv take the GFS growth directly when the target quarter is in it, else
AR. BoP and GFS are timed at GDP day − 1 and Business Indicators at − 2
(`gdp_offset_days`) instead of a fixed lag, which had BoP arriving after the cut
in 2022Q1 and 2022Q4. The statistical discrepancy is now modelled separately
(`DISC_METHOD`): zero, shrunk recent mean and AR(1) were within 0.02 pp of each
other at every horizon, so zero. Result on 2022+ targets: public and trade errors
on release eve are now ~0, but the expenditure read's RMSE there rose from 0.34
to 0.50, because the old public-demand errors had been offsetting the HFCE and
inventory misses (corr −0.64 since 2023). Blend unchanged at 0.195–0.223. The
remaining release-eve error is HFCE (MHSI coverage), inventories and the
discrepancy. Backtest history for GFS uses the national-accounts series it
equals. Reversible: yes. **MEDIUM**

**D27. Public investment in the business-investment bridge; NDIS hypothesis rejected;
no inventories lag.** The −0.64 offset found in D26 sits in business investment
(release-eve error corr +0.67 with public demand since 2023), consistent with
second-hand asset sales between business and government. GFS public investment
(spliced onto the identical national-accounts history) now enters the businv
bridge, coefficient ≈ −0.2; release-eve businv RMS error 0.147 → 0.132 pp, read
0.505 → 0.494. Public consumption in the HFCE bridge had the wrong sign for the
NDIS story and was not added. Private-only construction series made no difference.
A lagged inventories term improved leave-one-out fit (0.29 → 0.26) but worsened the
real-time backtest (inventories 0.240 → 0.257), so it was reverted. Reversible: yes. **LOW**

**D28. Imposed weight on the expenditure read.** Andrew's call. Inverse-MSE (and
covariance-optimal) weights gave the expenditure read only ~9–10% even on release
eve, because its error there (0.49 pp; 0.35 ex-2022) exceeds the RBA (0.22) and
labour (0.24) reads, and a perfect GDP(E) would still miss headline GDP by the
discrepancy (~0.2). With only 19 evaluation quarters, the weight now follows a
prior: 10% at 150 days, rising to 15% at 5 days, then 45% on release eve; labour and
RBA keep their estimated ratio. Backtest cost on 2022+ targets: blend RMSE on
release eve 0.195 → 0.267 pp (interval ±0.25 → ±0.34); other horizons unchanged
(0.20–0.22). Reversible: yes. **MEDIUM**

**D29. Production read (GDP(P)).** New sources: national accounts Table 6 (industry
GVA, chain volume; released with GDP) and Business Indicators Table 4 (sales by
industry, chain volume; GDP day − 2). Bridges per industry (R/production.R).
Business Indicators sales track industry GVA closely for services (corr 0.93–0.96
for professional, rental, administrative, accommodation; 0.85 wholesale), weakly
for mining (0.32), construction (0.46) and retail (0.49), which also use export
volumes, construction work done and real MHSI. Backtest history for the two
sources is seeded from the Dec 2026 ABS workbooks in data/backfill/abs_seed.
Backtest (2022+): 0.26 pp before its partial, 0.21 on release eve (0.18 vs GDP(P)).

**D30. Weight floor and when production enters.** Andrew's calls: every read is
floored at 20% throughout the cycle; the site shows only the expenditure read
until the production read's partial is out (two days before GDP), when GDP(E) and
GDP(P) split the national-accounts weight (20% each two days out, 22.5% each on
release eve). Backtest (2022+): release-eve blend RMSE 0.193 pp (vs 0.267 under
D28 alone), earlier horizons 0.20–0.23 (vs 0.20–0.22). Reversible: yes. **MEDIUM**

**D31. Weight cap.** Andrew's call: every read's weight is capped at 45%
(`WEIGHT_CAP`), mirroring the 20% floor. It binds only on the RBA read early in
the cycle (previously up to ~48%).

**D32. Income read (GDP(I)) parked.** Tested and not built into the nowcast. Volume
GDP(I) = nominal GDP(I) / GDP deflator (reproduces published growth to ~0.05 pp).
Upper-bound in-sample error with all partials known: 0.67 pp RMS vs headline (0.76
since 2022), against 0.36 pp SD for GDP(I)'s deviation from mean(GDP(E), GDP(P)).
mean(E, P) alone is within 0.06 pp of headline since 2022; adding the income
nowcast worsens it to 0.27. Details and the partials tested in methodology.md.
Revisit only if the profits (inventory valuation) and taxes-less-subsidies (GFS
subsidies) partials can be fixed. Andrew's call to park. **LOW**

**D33. Separate release-eve weights.** Andrew's call: on the day before GDP,
labour at most 15% and RBA at most 20%, outside the 20%/45% floor and cap; the
remaining 65% split between the national-accounts reads by backtest (2022+):
production 40% / expenditure 25% gives 0.190 pp RMSE (0.177 since 2023), against
0.210 for an equal split, 0.235 for expenditure 40% / production 25%, and 0.193
under D30. If the production read is missing, expenditure takes 65%.


**D34. Anticipate the counterpart of an early partial.** A review of the
combination layer found the blend got worse two days before GDP (RMSE 0.238,
against 0.209 at five days and 0.190 at one), a horizon the backtest grid had
never scored. Cause: Business Indicators inventories land two days before GDP,
Balance of Payments the day before, so for one day the expenditure read held
actual inventories next to AR-filled imports and lost the offset between them
(read RMSE 0.66). First fix was to hold inventories (and capex, which lands
before the GFS that offsets it) until the counterpart arrived: read 0.44.
Andrew ruled that out: the estimate must update on every release, and estimate
what the missing half will look like. Now (`anticipate_counterparts`): when
inventories are in and BoP is not, BoP debits for the target quarter are
predicted from inventories by OLS (t = 3.6, R2 0.26). Read 0.50 at two days;
blend 0.210 (0.199 at five days, 0.186 at one). Tested and left out because
they made the read worse or no better: monthly goods trade in that regression
(0.61), BoP credits on inventories (t = -0.9), GFS public investment on capex
(R2 0.00; 0.67). So capex day still updates on capex alone (read 0.48 at five
days against 0.43 at ten; 11 of 19 quarters have capex by then). Day 2 added
to the backtest grid. **MEDIUM**

**D35. Dwelling bridge without lagged approvals.** Building work done only.
Expenditure read better in 13-15 of 19 quarters at every horizon (0.446 to
0.421 at 45 days); blend about 0.003 lower. Chosen after seeing the bridge lose
to its own mean on the evaluation sample, so mildly selected. **LOW**

**D36. Ragged-edge shrinkage on hours.** The D19 rule (shrink a partial quarter
toward the no-data fill in proportion to the months missing) now applies to
hours in the labour read as it does to the bridge regressors. Labour read at 90
days 0.290 to 0.251; removes the spike when one month of hours is in. No blend
gain on 2022+. **LOW**

**D37. RBA read: year to target+2.** Andrew's call. The read is the SMP
year-ended forecast for the four quarters ending two quarters after the target
(was three, D24), divided by 4. RBA read 0.217 to 0.193-0.207; blend about 0.008
lower before release eve. The horizon was chosen among four on the evaluation
sample; all three nearer horizons beat target+3. The year now includes the
quarter before the target. `RBA_YE_AHEAD_Q`. **MEDIUM**

**D38. Fixes from the review.** (a) Release-eve rule applies only when the
production read is active; without it the ordinary weights apply (the old
fallback gave 65% to the expenditure read: 0.34 against 0.20). (b) The release
impacts start from yesterday's data at today's weights, so a step in the weights
went unreported and the table did not add up to the headline change; such steps
now get their own row, "Re-weighting (no new data)". **LOW**

**D39. Data-centre import offset.** Andrew's direction: releases must update the
estimate as they arrive and estimate what the offsetting release will show. On
capex day the missing piece is imports of data-centre equipment. Predicted BoP
debits now include `DC_IMPORT_SHARE` (0.73, from Andrew's data-centre note of
2 Dec 2026) times the change in IMT equipment capex, until BoP lands. Fixed, not
fitted: a fitted slope (0.6, t 1.4) took the expenditure read two days out from
0.50 to 0.64; the fixed share takes it to 0.44 and the blend from 0.210 to 0.197.
Helps in 10 of 19 quarters, hurts in 9; the gain is in the large data-centre
quarters. The reverse link (monthly capital-goods imports to investment and
imports) was tested four ways and not adopted; see methodology.md, "Data
centres". `ANTICIPATE` now takes several predictors per target, each with a
trigger series and an optional fixed coefficient. **MEDIUM**
