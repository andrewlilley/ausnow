## Backtest results

Generated 2026-12-20 from vintage `2026-12-21`. Pseudo-real-time, expanding windows, 43 target quarters (2016Q1-2026Q3), evaluated at 10 points in the release cycle. RMSE in percentage points of q/q GDP growth.

### Headline: evaluation sample (targets 2022Q1 onward)

Blend weights and the 80% intervals are estimated on this sample (DECISIONS.md D22).
Every model is estimated excluding 2020Q1-2021Q4; the lockdown and reopening
swings otherwise dominate least squares.

| Days to release | Labour read | Expenditure read | RBA read | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|---|
| 150 | 0.287 | 0.335 | 0.220 | **0.237** | 0.421 | 0.276 |
| 120 | 0.287 | 0.324 | 0.212 | **0.224** | 0.421 | 0.276 |
| 90 | 0.319 | 0.492 | 0.217 | **0.225** | 0.439 | 0.270 |
| 60 | 0.283 | 0.511 | 0.217 | **0.215** | 0.439 | 0.270 |
| 45 | 0.274 | 0.509 | 0.217 | **0.215** | 0.439 | 0.270 |
| 30 | 0.274 | 0.506 | 0.225 | **0.212** | 0.439 | 0.270 |
| 20 | 0.274 | 0.505 | 0.217 | **0.204** | 0.439 | 0.270 |
| 10 | 0.274 | 0.514 | 0.217 | **0.203** | 0.439 | 0.270 |
| 5 | 0.274 | 0.541 | 0.217 | **0.205** | 0.439 | 0.270 |
| 1 | 0.274 | 0.398 | 0.217 | **0.193** | 0.439 | 0.270 |

### Full sample (2016Q1-2026Q3)

| Days to release | Labour read | Expenditure read | RBA read | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|---|
| 150 | 1.504 | 1.511 | 1.662 | **1.460** | 1.523 | 1.497 |
| 120 | 1.472 | 1.510 | 1.661 | **1.448** | 1.523 | 1.497 |
| 90 | 1.270 | 1.531 | 1.586 | **1.358** | 1.527 | 1.496 |
| 60 | 1.223 | 1.534 | 1.586 | **1.337** | 1.527 | 1.497 |
| 45 | 1.236 | 1.534 | 1.586 | **1.338** | 1.527 | 1.497 |
| 30 | 1.236 | 1.533 | 1.587 | **1.337** | 1.527 | 1.497 |
| 20 | 1.236 | 1.533 | 1.484 | **1.288** | 1.527 | 1.497 |
| 10 | 1.236 | 1.530 | 1.484 | **1.286** | 1.527 | 1.497 |
| 5 | 1.236 | 1.544 | 1.484 | **1.287** | 1.527 | 1.497 |
| 1 | 1.236 | 1.631 | 1.484 | **1.301** | 1.527 | 1.497 |

### Blend weights

| Days to release | 1 | 5 | 10 | 20 | 30 | 45 | 60 | 90 | 120 | 150 |
|---|---|---|---|---|---|---|---|---|---|---|
| w(labour) | 0.33 | 0.34 | 0.35 | 0.35 | 0.35 | 0.35 | 0.32 | 0.30 | 0.28 | 0.29 |
| w(expenditure) | 0.15 | 0.11 | 0.10 | 0.10 | 0.10 | 0.10 | 0.11 | 0.15 | 0.18 | 0.21 |
| w(RBA) | 0.52 | 0.54 | 0.55 | 0.55 | 0.55 | 0.55 | 0.57 | 0.56 | 0.53 | 0.49 |

Blend beats AR(1) at every grid point with <=20 days to release: 2022+ **yes**, full sample **yes**.

