-- =====================================================================
-- Bechdel test & box office — BigQuery
-- Same layered structure as our project-week (Transfermarkt) project:
--   raw dataset  ->  cleaned view  ->  marts (tables ready for dashboards)
--
-- Project: wagon-boot-julia-gratti (location US)
-- Setup: datasets `bechdel_raw` and `bechdel_marts`; raw table `bechdel_raw.movies`
--        loaded from movies_bigquery.csv (same columns as the FiveThirtyEight CSV, without "$").
--        To recreate: create both datasets, upload the CSV as `movies` (Auto detect), run this file.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 0) Quick checks on the raw table
-- ---------------------------------------------------------------------
SELECT
  COUNT(*) AS total_movies,
  COUNT(DISTINCT imdb) AS unique_movies,
  COUNTIF(intgross_2013 IS NULL) AS missing_world_gross,
  COUNTIF(domgross_2013 IS NULL) AS missing_us_gross,
  MIN(year) AS first_year,
  MAX(year) AS last_year
FROM `bechdel_raw.movies`;


-- ---------------------------------------------------------------------
-- 1) Cleaned view: one row per movie, inflation-adjusted values in M USD
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW `bechdel_raw.movies_clean` AS
WITH base AS (
  SELECT
    imdb,
    -- titles come with HTML leftovers like "&amp;"
    REPLACE(REPLACE(title, '&amp;', '&'), '&#39;', "'") AS title,
    year,
    DIV(year, 10) * 10 AS decade,
    clean_test,
    binary AS bechdel_result,
    IF(binary = 'PASS', 1.0, 0.0) AS passes,
    -- where in the test the movie stops
    CASE clean_test
      WHEN 'nowomen' THEN '1. Fewer than 2 named women'
      WHEN 'notalk'  THEN '2. Women do not talk to each other'
      WHEN 'men'     THEN '3. They only talk about men'
      WHEN 'dubious' THEN '4. Dubious'
      WHEN 'ok'      THEN '5. Passes'
    END AS test_step,
    budget_2013 / 1e6 AS budget_m_usd,
    intgross_2013 / 1e6 AS world_gross_m_usd,
    domgross_2013 / 1e6 AS us_gross_m_usd
  FROM `bechdel_raw.movies`
  WHERE intgross_2013 IS NOT NULL
    AND domgross_2013 IS NOT NULL
),
quartiles AS (
SELECT
  *,
  -- "roi" = box-office-to-budget ratio (gross / budget). NOT profit or investor return:
  -- it ignores marketing, distribution and the cinemas' share. Name kept for the dashboard.
  SAFE_DIVIDE(world_gross_m_usd, budget_m_usd) AS roi,
  LN(budget_m_usd) AS log_budget,
  SAFE.LN(world_gross_m_usd) AS log_gross,
  -- budget quartiles (same idea as the budget tiers in the scouting mart)
  NTILE(4) OVER (ORDER BY budget_m_usd) AS budget_quartile
FROM base
)
SELECT
  *,
  -- readable labels for the dashboard
  CASE budget_quartile
    WHEN 1 THEN '1. Low budget (under $16M)'
    WHEN 2 THEN '2. Mid-low ($16-37M)'
    WHEN 3 THEN '3. Mid-high ($37-79M)'
    WHEN 4 THEN '4. High budget ($79M+)'
  END AS budget_group
FROM quartiles;


-- ---------------------------------------------------------------------
-- 2) Mart: pass rate per year + 5-year rolling average (window function)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE `bechdel_marts.mart_pass_rate_by_year` AS
WITH yearly AS (
  SELECT
    year,
    COUNT(*) AS nb_movies,
    SUM(passes) AS nb_pass,
    ROUND(AVG(passes) * 100, 1) AS pct_pass
  FROM `bechdel_raw.movies_clean`
  GROUP BY year
)
SELECT
  *,
  ROUND(
    AVG(pct_pass) OVER (ORDER BY year ROWS BETWEEN 2 PRECEDING AND 2 FOLLOWING),
    1
  ) AS pct_pass_rolling_5y
FROM yearly
ORDER BY year;


-- ---------------------------------------------------------------------
-- 3) Mart: decade summary + change vs previous decade (LAG)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE `bechdel_marts.mart_pass_rate_by_decade` AS
WITH decades AS (
  SELECT
    decade,
    COUNT(*) AS nb_movies,
    ROUND(AVG(passes) * 100, 1) AS pct_pass
  FROM `bechdel_raw.movies_clean`
  GROUP BY decade
)
SELECT
  *,
  pct_pass - LAG(pct_pass) OVER (ORDER BY decade) AS change_vs_prev_decade_pts
FROM decades
ORDER BY decade;


-- ---------------------------------------------------------------------
-- 4) Mart: the hypothesis — same budget quartile, PASS vs FAIL
--    Note: APPROX_QUANTILES gives APPROXIMATE medians (Python uses exact ones),
--    and NTILE(4) can split tied budgets differently from pandas qcut (2 movies differ).
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE `bechdel_marts.mart_budget_quartile_comparison` AS
SELECT
  budget_quartile,
  bechdel_result,
  COUNT(*) AS nb_movies,
  ROUND(MIN(budget_m_usd), 1) AS min_budget_m_usd,
  ROUND(MAX(budget_m_usd), 1) AS max_budget_m_usd,
  ROUND(APPROX_QUANTILES(world_gross_m_usd, 100)[OFFSET(50)], 1) AS median_world_gross_m_usd,
  ROUND(APPROX_QUANTILES(roi, 100)[OFFSET(50)], 2) AS median_roi,
  -- share of this result inside the quartile
  ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER (PARTITION BY budget_quartile), 1) AS pct_of_quartile
FROM `bechdel_raw.movies_clean`
GROUP BY budget_quartile, bechdel_result
ORDER BY budget_quartile, bechdel_result;


-- ---------------------------------------------------------------------
-- 5) Mart: where movies stop in the test, per decade
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE `bechdel_marts.mart_test_steps_by_decade` AS
SELECT
  decade,
  test_step,
  COUNT(*) AS nb_movies,
  ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER (PARTITION BY decade), 1) AS pct_of_decade
FROM `bechdel_raw.movies_clean`
GROUP BY decade, test_step
ORDER BY decade, test_step;


-- ---------------------------------------------------------------------
-- 6) Mart: correlations with box office (same idea as mart_scouting_correlations)
--    r = correlation, r² = % of the variation it "explains"
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE `bechdel_marts.mart_correlations` AS
WITH c AS (
  SELECT 'log_budget' AS feature_name, CORR(log_budget, log_gross) AS r, COUNT(*) AS n
  FROM `bechdel_raw.movies_clean` WHERE log_gross IS NOT NULL
  UNION ALL
  SELECT 'year', CORR(year, log_gross), COUNT(*)
  FROM `bechdel_raw.movies_clean` WHERE log_gross IS NOT NULL
  UNION ALL
  SELECT 'passes_bechdel', CORR(passes, log_gross), COUNT(*)
  FROM `bechdel_raw.movies_clean` WHERE log_gross IS NOT NULL
)
SELECT
  feature_name,
  ROUND(r, 3) AS correlation_r,
  ROUND(r * r * 100, 1) AS variance_explained_pct,
  n AS total_movies
FROM c
ORDER BY ABS(r) DESC;


-- ---------------------------------------------------------------------
-- 7) (Bonus) BigQuery ML: logistic regression — can budget, year and box office predict PASS?
-- ---------------------------------------------------------------------
CREATE OR REPLACE MODEL `bechdel_marts.model_pass_logistic`
OPTIONS (model_type = 'logistic_reg', input_label_cols = ['passes']) AS
SELECT log_budget, year, log_gross, passes
FROM `bechdel_raw.movies_clean`
WHERE log_gross IS NOT NULL;

-- Evaluate it (accuracy, precision, recall...)
SELECT * FROM ML.EVALUATE(MODEL `bechdel_marts.model_pass_logistic`);

-- Coefficients (negative log_budget = bigger budget, less likely to pass)
SELECT * FROM ML.WEIGHTS(MODEL `bechdel_marts.model_pass_logistic`);
