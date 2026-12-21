# AusNow methodology

AusNow produces a running estimate ("nowcast") of Australian quarterly real GDP growth
(q/q, seasonally adjusted, chain volume measures — the ABS 5206.0 headline) for every
quarter that has begun or ended but not yet been published. It updates every weekday
after the ABS 11:30am release window and attributes every movement to the data release
that caused it, in the spirit of the Atlanta Fed's GDPNow.

## Three reads, one blend

### Read 1 — the labour read (early signal)

GDP ≈ aggregate hours worked × labour productivity. In principle g_GDP ≈ g_hours +
productivity trend, but quarterly LFS hours are far noisier than GDP (sick leave,
holiday timing, sample rotation), so the read uses an estimated slope instead of 1:1:

```
g_GDP = a + b × g_hours (+ cyclical adjustment)
```

- **Hours**: monthly hours worked in all jobs (LFS 6202.0, seasonally adjusted),
  aggregated to a quarterly average. Missing months of the target quarter are filled
  with an AR(1) on m/m log growth; the site reports how many months are actually
  observed (0 observed months ⇒ the estimate is badged *model-only*).
- **a, b**: OLS over published quarters from 2015Q1, excluding 2020–21. Since 2022, b
  has been small (≈0.05–0.2): hours carry little quarterly signal for GDP, so the
  labour read sits close to trend growth. The 1:1 mapping used before Dec 2026 passed
  all of the hours noise into the read (DECISIONS.md D22).
- **Cyclical adjustment**: when the NAB survey is available in the drop folder, the
  productivity residual is regressed on the quarterly change in NAB capacity
  utilisation and the fitted adjustment applied. Without NAB the term is zero.

The labour read exists because hours for all three months of the quarter are known
~2 weeks after quarter end — months before the expenditure partials are complete. It
is a good initial read, not the best read, and its blend weight decays accordingly.

### Read 2 — the expenditure read (bridge equations, bottom-up)

Target GDP growth is decomposed into the 5206.0 expenditure components. For each
component a **bridge equation** maps published partials onto the component's quarterly
growth:

| Component | Bridge regressors |
|---|---|
| Household consumption | Monthly Household Spending Indicator (CPI-deflated), NAB conditions |
| Dwelling investment | Building work done |
| Ownership transfer costs | AR(1) |
| Business investment | Capex survey (CVM), engineering construction, NAB capacity utilisation |
| Public consumption / investment | Government Finance Statistics (quarterly, lands the day before GDP) |
| Inventories (contribution) | Second difference of Business Indicators inventories, scaled by GDP |
| Exports / imports | Quarterly BoP chain volume credits/debits; monthly nominal goods trade |
| Statistical discrepancy | Zero-mean AR |

Estimation: OLS on an expanding window (capped at 60 quarters, minimum 16
observations; below the minimum, or when a regressor is unavailable for the target
quarter, the component falls back to an AR(1) on its own growth). Monthly regressors
are aggregated to quarterly averages with AR(1)-filled ragged edges; quarterly
partials not yet published for the target quarter are AR(1)-forecast — so every
component always has a model-consistent estimate regardless of the data's ragged
edge.

Aggregation is bottom-up: components in growth-rate form are weighted by their
average chain-volume share of GDP over the last four published quarters (imports
negative); inventories and the statistical discrepancy enter directly as
contributions. Because chain-volume components do not add exactly, a bias-correction
constant (the mean bottom-up error over the last 12 published quarters, excluding
2020–21) is added. All bridges are estimated on quarters from 2015Q1, excluding
2020Q1–2021Q4. Public consumption and public investment are taken directly from
GFS Table 15 once it is published (the day before GDP), and the statistical
discrepancy is set to zero (DECISIONS.md D26).

### Read 3 — the RBA read (forecast anchor)

The latest RBA Statement on Monetary Policy forecast of year-ended GDP growth for
the four quarters ending two quarters after the target (to target + 2; D37), divided by
four. The SMP gives June and December points; quarters between are interpolated
linearly. Realised quarters are not used to back out a remainder: the read is the
RBA's view of growth over the year around the target quarter, which anchors the quarter before (and
while) the partials arrive. History: readrba's bundled SMP forecasts from Nov 2018
plus SMP tables collected Aug 2025 to Nov 2026, stored in
`data/manual/rba/smp_gdp_year_ended.csv`; each run appends a new SMP scraped by
readrba. A forecast is available from 7 days after its SMP month starts. A new SMP
is attributed like any other release ("RBA SMP forecast").

### The blend

```
nowcast = w_L(d) × labour read + w_E(d) × expenditure read + w_R(d) × RBA read
```

where `d` is days until the scheduled GDP release, plus `w_P(d) × production read`
once the production read is active. Weights (DECISIONS.md D28, D30, D31): every read's
weight lies between 20% and 45%. The national-accounts weight follows `EXP_WEIGHT_PRIOR` (20% after
the floor until release eve, then 45%). From two days before release, when
Business Indicators sales are out, the production read is active and that weight
is split equally between GDP(E) and GDP(P) (each at least 20%): headline GDP is the
average of the three measures. Labour and RBA share the remainder in the ratio of
their backtest inverse mean-squared errors (targets 2022Q1+). Release eve (the day before GDP) has
its own rule (D33): labour 15%, RBA 20%, production 40%, expenditure 25%. If the
production read is missing the rule is skipped and the ordinary weights apply.

Every release updates its own component and, in the same step, the expected value
of an offsetting release that is not out yet; nothing is held back. Until Balance
of Payments lands, BoP debits for the quarter are predicted from Business
Indicators inventories (imports go into stocks, D34) and from data-centre
equipment capex (the gear is imported, D39; see "Data centres").

### Read 4 — the production read (GDP(P), from two days out)

Industry gross value added (chain volume, SA; 19 industries plus ownership of
dwellings and taxes less subsidies on products), each bridged on its partial:
Business Indicators sales by industry (chain volume, out two days before GDP) for
14 industries, plus construction work done for construction, real household
spending for retail and export volumes for mining. Agriculture, public
administration, education, health, ownership of dwellings and taxes fall back to
AR(1). Contributions use four-quarter average GDP shares, plus a bias term as in
the expenditure read. Before Business Indicators sales are out the read is only AR
fills (backtest RMSE ≈0.26 pp, no better than trend), so it is not used or shown.
On release eve its RMSE is 0.21 pp against headline GDP (0.18 against GDP(P)), and
its errors are uncorrelated with the expenditure read's (−0.03).

## Notes on the expenditure read

**Why it is not sharp on the eve of release.** By the day before GDP the read has
trade (Balance of Payments) and public demand (GFS Table 15, identical to the
national-accounts figures). The remaining error is household consumption,
inventories and the statistical discrepancy. The discrepancy (headline GDP less
GDP(E)) is invisible to expenditure partials and is set to zero (DECISIONS.md D26).

**Offsetting public and private errors.** While public demand ran on an AR
fallback, its errors offset misses elsewhere: since 2023 they correlated at −0.64,
so making public demand exact raised the read's release-eve RMSE from 0.34 to 0.50
pp. The offset sits mainly in business investment, whose release-eve error
correlates +0.67 with public demand. The likely cause is second-hand asset sales
between business and government, which move the two sectors' investment in
opposite directions and are invisible to capex and construction surveys. In the
business-investment bridge, public investment enters at −0.20 (t = −2.6; R² 0.64 →
0.70, 2015+ ex 2020–21); it is now included and, as GFS arrives the day before GDP,
enters on release eve only. Using private-sector-only engineering and building
construction made no difference.

**Inventories.** Business Indicators total inventories (SA, CVM) explains about
half the variance of the national-accounts inventory contribution (R² 0.51,
leave-one-out RMSE 0.29 pp against an SD of 0.40). Industry splits do worse out of
sample (0.37–0.39); imports add nothing. Last quarter's contribution enters at −0.37
in-sample (leave-one-out RMSE 0.26), but in the real-time backtest it made the read
worse, so it is not used. Farm stocks have no ABS partial; the national accounts'
sector split of inventories is only published unadjusted.

## Data centres

Data-centre equipment is almost all imported: it adds to business investment and
takes most of that back through imports. The two sides are published days apart
(capex 3–6 days before GDP, Balance of Payments the day before), so a model that
books the investment and waits for the imports overshoots and then drops. In
2026Q3 the expenditure read stood at 1.43% two days out against 0.34%.

**Forward link, capex to imports (in the model, D39).** `x_imt` is the change in
equipment capex of the information media and telecommunications industry (ABS
5625.0, series A3515938T) as a percentage of last quarter's imports. When it is in
for the target quarter and BoP is not, `anticipate_counterparts` adds
`DC_IMPORT_SHARE` × `x_imt` to predicted BoP debits. `DC_IMPORT_SHARE` = 0.73 is
the import share from the data-centre note of 2 December 2026; it is fixed.
Contributions to GDP growth, 2023Q1–2026Q3: business investment on IMT equipment
0.92 (t 7.5); imports on IMT equipment 0.61 (t 1.4); net 0.31. Expenditure read
two days out, 2022+: no rule 0.50, fitted slope 0.64, half-fitted 0.52, fixed
share 0.44 (10 quarters better, 9 worse). Five days out 0.50 against 0.48: no
gain, because under the timing rule capex is rarely in by then. Blend two days
out 0.210 to 0.197.

**Reverse link, monthly capital-goods imports to investment (tested, not used).**
Capital-goods imports (ABS 5368.0, A2718612W) arrive weeks before capex. As
contributions to GDP growth they go with business investment (0.85–0.98, t 2.9)
and imports (1.1, t 2.0–2.8); net effect on GDP about zero. Real-time tests of
the expenditure read, 2022+ (45 days / 2 days out; current 0.421 / 0.502 before
the forward link):

| Variant | 45 days | 2 days |
|---|---|---|
| Predict capex from capital-goods imports | 0.410 | 0.503 |
| Predict BoP debits from capital-goods imports | 0.441 | 0.439 |
| Both | 0.430 | 0.439 |
| Implied IMT equipment with the 0.73 offset | 0.436 | 0.438 |

Predicting capex gains 0.01 but moves 2026Q3 the wrong way (0.77 against 0.69,
outcome 0.34); every version that touches imports mid-quarter is worse, because
monthly trade is nominal, goods only, and a poor guide to quarterly import
volumes. None adopted.

## Why there is no income read (GDP(I))

Headline GDP is the simple average of GDP(E), GDP(P) and GDP(I) in chain volume
terms. Volume GDP(I) is nominal income deflated by the GDP deflator: deflating
nominal GDP(I) reproduces published volume GDP(I) growth to within about 0.05 pp.

Partials tested (2015Q1+ ex 2020–21, q/q growth):

| Income component (share of GDP) | Partial | Corr | Residual |
|---|---|---|---|
| Compensation of employees (49%) | Business Indicators wages | 0.90 | 0.28% |
| Private non-financial corporations GOS (19%) | BI company gross operating profits | 0.82 | 2.7% |
| Gross mixed income (7%) | BI unincorporated gross operating profits | 0.53 | 2.6% |
| Taxes less subsidies on production and imports (9%) | none (SD of growth 2.75%) | – | – |
| GDP deflator | CPI, export and import deflators | R² 0.88 | LOO 0.41 pp |

With every partial known exactly (an in-sample, leave-one-out upper bound), the
income read misses headline GDP by 0.67 pp RMS (0.76 since 2022): nominal income
errs by 0.72 pp, mostly profits and taxes less subsidies. With GDP(E) and GDP(P)
known exactly, their average is within 0.12 pp of headline GDP (0.06 since 2022);
adding the income nowcast as a third member worsens that to 0.23 (0.27). GDP(I)'s
deviation from the other two measures has an SD of only 0.36 pp, so an income read
helps only once its error is well below that. Parked (DECISIONS.md D32). Routes
back, if wanted: the national-accounts treatment of inventory valuation in profits,
GFS subsidies for taxes less subsidies, and the BoP for export and import prices.

## Release attribution

When a run detects new data (new observations *or revisions* — both count, and a new
NAB file in the drop folder is a release like any other), the changed sources are
swapped into the previous vintage one at a time in publication order, recomputing the
full blended nowcast after each swap. Each release's impact is the change it causes;
impacts sum exactly to the total movement between runs by construction. Every
attribution is persisted in `data/release_impacts.csv`.

## Quarter lifecycle

Live targets at any date are all quarters after the latest published GDP quarter up
to the quarter containing today — normally the completed-but-unreleased quarter and
the current quarter. When the ABS publishes GDP for quarter Q, the final nowcast
error for Q (both reads and the blend) is recorded in `data/final_errors.csv`, Q is
retired to the site archive, and the state machine promotes the next quarters. GDP
release dates follow the ABS pattern (first Wednesday of March/June/September/
December), cross-checked against the scraped ABS release calendar.

## Backtest design

Pseudo-real-time evaluation over targets from 2016Q1: for each target quarter and
each of 10 points in the release cycle (150 down to 1 days before release), the
dataset is truncated to what had been published by that date (using each series'
publication lag, and the exact release-date rule for national accounts), all bridges
and the productivity trend are re-estimated on the truncated sample, and both reads
are recorded against the eventual outcome, alongside two benchmarks: an AR(1) on
published GDP growth and the historical mean.

**Honest limitations** (DECISIONS.md D8): true historical vintages are mostly
unavailable for Australia, so the backtest uses *current* vintages with historically
accurate availability patterns. This flatters bridge fits somewhat relative to
genuine real-time operation (revisions are absent). The MHSI series history predates
the publication's launch; its early "availability" is therefore approximate. NAB
survey history accumulates in the drop folder only from deployment, so the backtest
runs without NAB terms. The vintage archive this system builds going forward will
allow a genuine real-time evaluation in time. The blend-weight path and the RMSEs behind
the intervals are estimated on targets from 2022Q1 onward (DECISIONS.md D22).

Intervals shown on the site are ±1.28 × backtest RMSE of the blend (targets 2022Q1+) at the
matching point in the release cycle (≈80% interval), linearly interpolated.

## Backtest results

See [backtest_results.md](backtest_results.md) (regenerated whenever
`scripts/backtest.R` runs; summary CSVs in `data/backtest_summary.csv` and the site's
accuracy chart are built from the same numbers).
