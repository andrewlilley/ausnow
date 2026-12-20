## Backtest results

Generated 2026-12-20 from vintage `2026-12-21`. Pseudo-real-time, expanding windows, 43 target quarters (2016Q1-2026Q3), evaluated at 10 points in the release cycle. RMSE in percentage points of q/q GDP growth.

### Headline: evaluation sample (targets 2022Q1 onward)

Blend weights and the 80% intervals are estimated on this sample (DECISIONS.md D22).
Every model is estimated excluding 2020Q1-2021Q4; the lockdown and reopening
swings otherwise dominate least squares.

| Days to release | Labour read | Expenditure read | RBA read | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|---|
| 150 | 0.251 | 0.368 | 0.220 | **0.223** | 0.264 | 0.271 |
| 120 | 0.249 | 0.360 | 0.212 | **0.212** | 0.264 | 0.271 |
| 90 | 0.290 | 0.430 | 0.217 | **0.218** | 0.309 | 0.267 |
| 60 | 0.248 | 0.448 | 0.217 | **0.208** | 0.309 | 0.267 |
| 45 | 0.238 | 0.446 | 0.217 | **0.206** | 0.309 | 0.267 |
| 30 | 0.238 | 0.442 | 0.225 | **0.203** | 0.309 | 0.267 |
| 20 | 0.238 | 0.440 | 0.217 | **0.198** | 0.309 | 0.267 |
| 10 | 0.238 | 0.451 | 0.217 | **0.197** | 0.309 | 0.267 |
| 5 | 0.238 | 0.504 | 0.217 | **0.198** | 0.309 | 0.267 |
| 1 | 0.238 | 0.505 | 0.217 | **0.195** | 0.309 | 0.267 |

### Full sample (2016Q1-2026Q3)

| Days to release | Labour read | Expenditure read | RBA read | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|---|
| 150 | 1.501 | 1.521 | 1.662 | **1.462** | 1.697 | 1.697 |
| 120 | 1.468 | 1.519 | 1.661 | **1.448** | 1.697 | 1.697 |
| 90 | 1.277 | 1.532 | 1.586 | **1.354** | 1.677 | 1.672 |
| 60 | 1.222 | 1.535 | 1.586 | **1.333** | 1.677 | 1.672 |
| 45 | 1.235 | 1.534 | 1.586 | **1.333** | 1.677 | 1.672 |
| 30 | 1.235 | 1.533 | 1.587 | **1.331** | 1.677 | 1.672 |
| 20 | 1.235 | 1.533 | 1.484 | **1.288** | 1.677 | 1.672 |
| 10 | 1.235 | 1.534 | 1.484 | **1.286** | 1.677 | 1.672 |
| 5 | 1.235 | 1.531 | 1.484 | **1.284** | 1.677 | 1.672 |
| 1 | 1.235 | 1.658 | 1.484 | **1.290** | 1.677 | 1.672 |

### Blend weights

| Days to release | 1 | 5 | 10 | 20 | 30 | 45 | 60 | 90 | 120 | 150 |
|---|---|---|---|---|---|---|---|---|---|---|
| w(labour) | 0.41 | 0.41 | 0.41 | 0.41 | 0.41 | 0.40 | 0.36 | 0.35 | 0.34 | 0.36 |
| w(expenditure) | 0.09 | 0.10 | 0.11 | 0.12 | 0.12 | 0.12 | 0.12 | 0.14 | 0.16 | 0.17 |
| w(RBA) | 0.50 | 0.49 | 0.49 | 0.48 | 0.48 | 0.48 | 0.51 | 0.51 | 0.50 | 0.47 |

Blend beats AR(1) at every grid point with <=20 days to release: 2022+ **yes**, full sample **yes**.

