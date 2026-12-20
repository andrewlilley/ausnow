## Backtest results

Generated 2026-12-20 from vintage `2026-12-21`. Pseudo-real-time, expanding windows, 43 target quarters (2016Q1-2026Q3), evaluated at 10 points in the release cycle. RMSE in percentage points of q/q GDP growth.

### Headline: evaluation sample (targets 2022Q1 onward)

Blend weights and the 80% intervals are estimated on this sample (DECISIONS.md D22).
Every model is estimated excluding 2020Q1-2021Q4; the lockdown and reopening
swings otherwise dominate least squares.

| Days to release | Labour read | Expenditure read | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|
| 150 | 0.286 | 0.335 | **0.300** | 0.421 | 0.276 |
| 120 | 0.284 | 0.324 | **0.290** | 0.421 | 0.276 |
| 90 | 0.291 | 0.492 | **0.310** | 0.439 | 0.270 |
| 60 | 0.278 | 0.511 | **0.293** | 0.439 | 0.270 |
| 45 | 0.275 | 0.509 | **0.289** | 0.439 | 0.270 |
| 30 | 0.275 | 0.506 | **0.285** | 0.439 | 0.270 |
| 20 | 0.275 | 0.505 | **0.283** | 0.439 | 0.270 |
| 10 | 0.275 | 0.514 | **0.285** | 0.439 | 0.270 |
| 5 | 0.275 | 0.541 | **0.286** | 0.439 | 0.270 |
| 1 | 0.275 | 0.398 | **0.249** | 0.439 | 0.270 |

### Full sample (2016Q1-2026Q3)

| Days to release | Labour read | Expenditure read | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|
| 150 | 1.501 | 1.511 | **1.502** | 1.523 | 1.497 |
| 120 | 1.490 | 1.510 | **1.495** | 1.523 | 1.497 |
| 90 | 1.427 | 1.531 | **1.451** | 1.527 | 1.496 |
| 60 | 1.414 | 1.534 | **1.435** | 1.527 | 1.497 |
| 45 | 1.418 | 1.534 | **1.438** | 1.527 | 1.497 |
| 30 | 1.418 | 1.533 | **1.437** | 1.527 | 1.497 |
| 20 | 1.418 | 1.533 | **1.437** | 1.527 | 1.497 |
| 10 | 1.418 | 1.530 | **1.434** | 1.527 | 1.497 |
| 5 | 1.418 | 1.544 | **1.434** | 1.527 | 1.497 |
| 1 | 1.418 | 1.631 | **1.455** | 1.527 | 1.497 |

### Blend weight on the labour read

| Days to release | 1 | 5 | 10 | 20 | 30 | 45 | 60 | 90 | 120 | 150 |
|---|---|---|---|---|---|---|---|---|---|---|
| w(labour) | 0.68 | 0.75 | 0.78 | 0.77 | 0.77 | 0.77 | 0.76 | 0.69 | 0.63 | 0.58 |

Blend beats AR(1) at every grid point with <=20 days to release: 2022+ **yes**, full sample **yes**.

