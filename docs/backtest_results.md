## Backtest results

Generated 2026-12-20 from vintage `2026-12-21`. Pseudo-real-time, expanding windows, 43 target quarters (2016Q1-2026Q3), evaluated at 10 points in the release cycle. RMSE in percentage points of q/q GDP growth.

### Headline: evaluation sample (targets 2022Q1 onward)

Blend weights and the 80% intervals are estimated on this sample (DECISIONS.md D22).
Every model is estimated excluding 2020Q1-2021Q4; the lockdown and reopening
swings otherwise dominate least squares.

| Days to release | Labour read | Expenditure read | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|
| 150 | 0.287 | 0.335 | **0.301** | 0.421 | 0.276 |
| 120 | 0.287 | 0.324 | **0.290** | 0.421 | 0.276 |
| 90 | 0.319 | 0.492 | **0.318** | 0.439 | 0.270 |
| 60 | 0.283 | 0.511 | **0.289** | 0.439 | 0.270 |
| 45 | 0.274 | 0.509 | **0.282** | 0.439 | 0.270 |
| 30 | 0.274 | 0.506 | **0.277** | 0.439 | 0.270 |
| 20 | 0.274 | 0.505 | **0.277** | 0.439 | 0.270 |
| 10 | 0.274 | 0.514 | **0.278** | 0.439 | 0.270 |
| 5 | 0.274 | 0.541 | **0.279** | 0.439 | 0.270 |
| 1 | 0.274 | 0.398 | **0.238** | 0.439 | 0.270 |

### Full sample (2016Q1-2026Q3)

| Days to release | Labour read | Expenditure read | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|
| 150 | 1.504 | 1.511 | **1.504** | 1.523 | 1.497 |
| 120 | 1.472 | 1.510 | **1.484** | 1.523 | 1.497 |
| 90 | 1.270 | 1.531 | **1.341** | 1.527 | 1.496 |
| 60 | 1.223 | 1.534 | **1.291** | 1.527 | 1.497 |
| 45 | 1.236 | 1.534 | **1.295** | 1.527 | 1.497 |
| 30 | 1.236 | 1.533 | **1.294** | 1.527 | 1.497 |
| 20 | 1.236 | 1.533 | **1.294** | 1.527 | 1.497 |
| 10 | 1.236 | 1.530 | **1.290** | 1.527 | 1.497 |
| 5 | 1.236 | 1.544 | **1.296** | 1.527 | 1.497 |
| 1 | 1.236 | 1.631 | **1.328** | 1.527 | 1.497 |

### Blend weight on the labour read

| Days to release | 1 | 5 | 10 | 20 | 30 | 45 | 60 | 90 | 120 | 150 |
|---|---|---|---|---|---|---|---|---|---|---|
| w(labour) | 0.68 | 0.75 | 0.78 | 0.77 | 0.77 | 0.77 | 0.75 | 0.68 | 0.61 | 0.58 |

Blend beats AR(1) at every grid point with <=20 days to release: 2022+ **yes**, full sample **yes**.

