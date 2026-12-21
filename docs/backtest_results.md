## Backtest results

Generated 2026-12-21 from vintage `2026-12-21`. Pseudo-real-time, expanding windows, 43 target quarters (2016Q1-2026Q3), evaluated at 11 points in the release cycle. RMSE in percentage points of q/q GDP growth.

### Headline: evaluation sample (targets 2022Q1 onward)

Blend weights and the 80% intervals are estimated on this sample (DECISIONS.md D22).
Every model is estimated excluding 2020Q1-2021Q4; the lockdown and reopening
swings otherwise dominate least squares.

| Days to release | Labour read | Expenditure read | RBA read | Production read* | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|---|---|
| 150 | 0.251 | 0.338 | 0.207 | 0.262 | **0.217** | 0.264 | 0.271 |
| 120 | 0.249 | 0.333 | 0.186 | 0.261 | **0.205** | 0.264 | 0.271 |
| 90 | 0.251 | 0.405 | 0.204 | 0.262 | **0.212** | 0.309 | 0.267 |
| 60 | 0.240 | 0.423 | 0.204 | 0.261 | **0.208** | 0.309 | 0.267 |
| 45 | 0.238 | 0.421 | 0.204 | 0.261 | **0.204** | 0.309 | 0.267 |
| 30 | 0.238 | 0.416 | 0.204 | 0.260 | **0.197** | 0.309 | 0.267 |
| 20 | 0.238 | 0.414 | 0.193 | 0.260 | **0.194** | 0.309 | 0.267 |
| 10 | 0.238 | 0.428 | 0.193 | 0.262 | **0.195** | 0.309 | 0.267 |
| 5 | 0.238 | 0.483 | 0.193 | 0.267 | **0.199** | 0.309 | 0.267 |
| 2 | 0.238 | 0.502 | 0.193 | 0.223 | **0.210** | 0.309 | 0.267 |
| 1 | 0.238 | 0.463 | 0.193 | 0.208 | **0.186** | 0.309 | 0.267 |

*The production read enters the blend only from two days before release, once Business Indicators sales are out.

### Full sample (2016Q1-2026Q3)

| Days to release | Labour read | Expenditure read | RBA read | Production read* | Blend | AR(1) | Hist. mean |
|---|---|---|---|---|---|---|---|
| 150 | 1.501 | 1.514 | 1.742 | 1.495 | **1.494** | 1.697 | 1.697 |
| 120 | 1.468 | 1.513 | 1.741 | 1.495 | **1.481** | 1.697 | 1.697 |
| 90 | 1.399 | 1.529 | 1.441 | 1.498 | **1.342** | 1.677 | 1.672 |
| 60 | 1.302 | 1.531 | 1.441 | 1.499 | **1.309** | 1.677 | 1.672 |
| 45 | 1.235 | 1.531 | 1.441 | 1.499 | **1.286** | 1.677 | 1.672 |
| 30 | 1.235 | 1.530 | 1.441 | 1.499 | **1.286** | 1.677 | 1.672 |
| 20 | 1.235 | 1.530 | 1.356 | 1.499 | **1.248** | 1.677 | 1.672 |
| 10 | 1.235 | 1.531 | 1.356 | 1.499 | **1.248** | 1.677 | 1.672 |
| 5 | 1.235 | 1.523 | 1.356 | 1.496 | **1.246** | 1.677 | 1.672 |
| 2 | 1.235 | 1.441 | 1.356 | 0.765 | **1.138** | 1.677 | 1.672 |
| 1 | 1.235 | 1.665 | 1.356 | 0.705 | **1.092** | 1.677 | 1.672 |

*The production read enters the blend only from two days before release, once Business Indicators sales are out.

### Blend weights

| Days to release | 1 | 2 | 5 | 10 | 20 | 30 | 45 | 60 | 90 | 120 | 150 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| w(labour) | 0.15 | 0.24 | 0.35 | 0.35 | 0.35 | 0.35 | 0.35 | 0.35 | 0.35 | 0.35 | 0.35 |
| w(expenditure) | 0.25 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 | 0.20 |
| w(RBA) | 0.20 | 0.36 | 0.45 | 0.45 | 0.45 | 0.45 | 0.45 | 0.45 | 0.45 | 0.45 | 0.45 |
| w(production) | 0.40 | 0.20 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 | 0.00 |

Blend beats AR(1) at every grid point with <=20 days to release: 2022+ **yes**, full sample **yes**.

