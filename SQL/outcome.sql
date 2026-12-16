-- Mortality status, follow-up months, and underlying cause of death.
-- Mirrors outcome() in R/recode.R.
CREATE OR REPLACE TABLE outcome AS
SELECT
  SEQN,
  CASE WHEN eligstat = 1 THEN 1 WHEN eligstat IS NOT NULL THEN 0 END AS eligible_mort,
  mortstat   AS died,
  permth_exm AS follow_months,
  ucod
FROM mort;
