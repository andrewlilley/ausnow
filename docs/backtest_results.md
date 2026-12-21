## Backtest results

Generated 2026-12-20 from vintage `2026-12-21`. Pseudo-real-time, expanding windows, 43 target quarters (2016Q1-2026Q3), evaluated at 11 points in the release cycle. RMSE in percentage points of q/q GDP growth.

### Headline: evaluation sample (targets 2022Q1 onward)

Blend weights and the 80% intervals are estimated on this sample (DECISIONS.md D22).
Every model is estimated excluding 2020Q1-2021Q4; the lockdown and reopening
swings otherwise dominate least squares.

| Days to release | Labour read | Expenditure read | RBA read | Production read* | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|---|---|
| 150 | 0.251 | 0.368 | 0.220 | 0.262 | **0.226** | 0.264 | 0.271 |
| 120 | 0.249 | 0.360 | 0.212 | 0.261 | **0.216** | 0.264 | 0.271 |
| 90 | 0.290 | 0.430 | 0.217 | 0.262 | **0.224** | 0.309 | 0.267 |
| 60 | 0.248 | 0.448 | 0.217 | 0.261 | **0.216** | 0.309 | 0.267 |
| 45 | 0.238 | 0.446 | 0.217 | 0.261 | **0.214** | 0.309 | 0.267 |
| 30 | 0.238 | 0.442 | 0.225 | 0.260 | **0.210** | 0.309 | 0.267 |
| 20 | 0.238 | 0.440 | 0.217 | 0.260 | **0.204** | 0.309 | 0.267 |
| 10 | 0.238 | 0.451 | 0.217 | 0.262 | **0.204** | 0.309 | 0.267 |
| 5 | 0.238 | 0.463 | 0.217 | 0.267 | **0.205** | 0.309 | 0.267 |
| 2 | 0.238 | 0.461 | 0.217 | 0.223 | **0.199** | 0.309 | 0.267 |
| 1 | 0.238 | 0.494 | 0.217 | 0.208 | **0.190** | 0.309 | 0.267 |

*The production read enters the blend only from two days before release, once Business Indicators sales are out.

### Full sample (2016Q1-2026Q3)

| Days to release | Labour read | Expenditure read | RBA read | Production read* | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|---|---|
| 150 | 1.501 | 1.521 | 1.662 | 1.495 | **1.464** | 1.697 | 1.697 |
| 120 | 1.468 | 1.519 | 1.661 | 1.495 | **1.452** | 1.697 | 1.697 |
| 90 | 1.277 | 1.532 | 1.586 | 1.498 | **1.360** | 1.677 | 1.672 |
| 60 | 1.222 | 1.535 | 1.586 | 1.499 | **1.345** | 1.677 | 1.672 |
| 45 | 1.235 | 1.534 | 1.586 | 1.499 | **1.349** | 1.677 | 1.672 |
| 30 | 1.235 | 1.533 | 1.587 | 1.499 | **1.347** | 1.677 | 1.672 |
| 20 | 1.235 | 1.533 | 1.484 | 1.499 | **1.307** | 1.677 | 1.672 |
| 10 | 1.235 | 1.534 | 1.484 | 1.499 | **1.307** | 1.677 | 1.672 |
| 5 | 1.235 | 1.526 | 1.484 | 1.496 | **1.305** | 1.677 | 1.672 |
| 2 | 1.235 | 1.525 | 1.484 | 0.765 | **1.201** | 1.677 | 1.672 |
| 1 | 1.235 | 1.673 | 1.484 | 0.705 | **1.115** | 1.677 | 1.672 |

*The production read enters the blend only from two days before release, once Business Indicators sales are out.

### Blend weights

| Days to release | 1 | 2 | 5 | 10 | 20 | 30 | 45 | 60 | 90 | 120 | 150 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| w(labour) | 0.15 | 0.27 | 0.36 | 0.36 | 0.37 | 0.37 | 0.36 | 0.35 | 0.35 | 0.35 | 0.35 |
| w(expenditure) | 0.25 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 |
| w(RBA) | 0.20 | 0.33 | 0.44 | 0.44 | 0.43 | 0.43 | 0.44 | 0.45 | 0.45 | 0.45 | 0.45 |
| w(production) | 0.40 | 0.20 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 |

Blend beats AR(1) at every grid point with <=20 days to release: 2022+ **yes**, full sample **yes**.

