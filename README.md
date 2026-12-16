# 🎬 Bechdel test & box office

**Do movies with women talking to each other earn less?**
Final project — Le Wagon Data Analytics, batch #2394.

## Hypothesis (starting point)
Among movies with similar budgets, those that pass the [Bechdel test](https://en.wikipedia.org/wiki/Bechdel_test) earn as much or more at the box office than those that fail.

**Result:** in this sample we found no statistically significant association between passing the test and box office revenue after adjusting for budget and year. This does not prove the two groups earn the same, so it does not confirm the hypothesis either. What does stand out: higher-budget movies were less likely to pass.

## Data
[FiveThirtyEight — bechdel/movies.csv](https://github.com/fivethirtyeight/data/tree/master/bechdel): 1,794 movies (1970–2013), inflation-adjusted to 2013 USD. The file has no country column.
Cleaning: 18 movies (1.0%) have no box office data and were dropped → **1,776 movies analysed**.

## Tools
BigQuery (SQL: layered raw → clean view → marts, CTEs, window functions, correlations, BigQuery ML) · Python (pandas, seaborn, scipy, statsmodels, scikit-learn) · Jupyter

## Key findings
- **No clear box-office difference:** within each budget quartile, revenue and box-office-to-budget ratio show no statistically significant difference between PASS and FAIL (Mann-Whitney, all p > 0.4). Regression on log(gross) with budget and year: passing −2.5%, p = 0.68, 95% CI −14% to +10%. Not significant, and too wide to claim equality.
- **Big budgets pass less:** only **33%** of the highest-budget movies pass the test vs **52%** of low-budget ones (chi-square p ≈ 1.5e-9).
- **Pass rate over time (this sample):** from 26% in the 1970s to ~45–49% since the 1990s. 2010–2013 is a partial period.
- **Matched "twins" (exploratory):** each passing movie vs its nearest failing movie by year and budget (similar, not identical; a FAIL movie can be reused in several pairs). The passing one earned more in 53% of pairs (median +13%). Because pairs are not independent, the Wilcoxon p = 0.09 is not used as evidence.
- **ML:** adding "passes the test" doesn't improve prediction of log(gross): test R² 0.512 without vs 0.510 with it (5-fold CV 0.424 vs 0.421). Budget is strongly associated with box office revenue (r² ≈ 45% of the variation in log gross).

![Pass rate by budget](figures/04_pass_rate_by_budget.png)

## Files
- `bechdel_box_office.ipynb` — full analysis (cleaning, EDA, statistical tests, ML)
- `bigquery_queries.sql` — SQL used in BigQuery (on `movies_bigquery.csv`, same data with BigQuery-friendly column names)
- `figures/` — charts for the presentation

## Notes on the metrics
- `roi` (column name kept for compatibility) is a **box-office-to-budget ratio** = worldwide gross ÷ budget. It is not profit or investor return: it ignores marketing, distribution and the cinemas' share.
- Python uses exact medians; BigQuery uses `APPROX_QUANTILES` (approximate medians). Budget quartiles: `pd.qcut` in Python vs `NTILE(4)` in SQL. They differ for 2 of 1,776 movies (≤ 0.2 points in pass rates).

## Limitations
Correlation ≠ causation · data ends in 2013 · movie genre not included (next step).
