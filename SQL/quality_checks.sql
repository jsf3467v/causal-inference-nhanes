-- The four counts parity_check() compares against r_checks() in R/parity.R.
-- The pipeline joins on `check`, so the names must match that function.
SELECT 'analysis_rows' AS check, COUNT(*)           AS value FROM analysis_table
UNION ALL
SELECT 'study_rows',        COUNT(*)                      FROM study_cohort
UNION ALL
SELECT 'met_guideline',     SUM(met_guideline)            FROM study_cohort
UNION ALL
SELECT 'deaths',            SUM(died)                     FROM study_cohort;
