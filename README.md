# 🎬 Bechdel test & box office

**Do movies with women talking to each other earn less?**
Final project — Le Wagon Data Analytics, batch #2394.

## Hypothesis
Among movies with similar budgets, those that pass the [Bechdel test](https://en.wikipedia.org/wiki/Bechdel_test) earn as much or more at the box office than those that fail.

## Data
[FiveThirtyEight — bechdel/movies.csv](https://github.com/fivethirtyeight/data/tree/master/bechdel): 1,794 movies (1970–2013), inflation-adjusted to 2013 USD.

## Tools
BigQuery (SQL: layered raw → clean view → marts, CTEs, window functions, correlations, BigQuery ML) · Python (pandas, seaborn, scipy, statsmodels, scikit-learn) · Jupyter

## Key findings
- **Same performance:** within each budget quartile, movies that pass earn the same revenue and ROI (Mann-Whitney, all p > 0.4; OLS effect −2.5%, p = 0.68).
- **Less money:** only **33%** of the highest-budget movies pass the test vs **52%** of low-budget ones (chi-square p ≈ 1e-9).
- **Progress stalled:** pass rate went from 26% (1970s) to ~45–49% since the 1990s.
- **Matched twins:** each passing movie vs its nearest-neighbour failing movie (same year & budget): the passing one earns more in 53% of pairs (median +13%, Wilcoxon p = 0.09).
- **ML:** adding "passes the test" doesn't improve box-office prediction (R² ≈ 0.51 either way); budget is what drives revenue.

![Pass rate by budget](figures/04_pass_rate_by_budget.png)

## Files
- `bechdel_box_office.ipynb` — full analysis (cleaning, EDA, statistical tests, ML)
- `bigquery_queries.sql` — SQL used in BigQuery (on `movies_bigquery.csv`, same data with BigQuery-friendly column names)
- `figures/` — charts for the presentation

## Limitations
Correlation ≠ causation · data ends in 2013 · movie genre not included (next step).
