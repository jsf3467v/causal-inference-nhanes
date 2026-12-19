[![CI](https://github.com/r97vf893u/causal-inference-nhanes/actions/workflows/ci.yml/badge.svg)](https://github.com/r97vf893u/causal-inference-nhanes/actions/workflows/ci.yml)

# Does Meeting the Aerobic Activity Guideline Lower Mortality

The project answers this question in two acts. The first act measures how well baseline characteristics predict death within five years. The second act estimates the causal effect of the activity itself, which requires separating that effect from the many ways active and inactive adults already differ at baseline.

The data are six cycles of the National Health and Nutrition Examination Survey (NHANES) from 2007 through 2018, linked to mortality records through 2019. The cohort is adults age 40 and older who were eligible for mortality follow-up, attended the examination, and reported a known activity level. Activity is leisure-time aerobic minutes per week in moderate equivalents, with vigorous minutes counted twice, and 150 minutes marks the guideline threshold.

**[Read the full report](https://r97vf893u.github.io/causal-inference-nhanes/)**, which continuous integration renders and publishes on every push to main.

## Result

The estimated effect of meeting the guideline is a 2.6 percentage point reduction in five-year mortality risk among those who meet it. The population average treatment effect on the treated is $-0.0257$, with a 95% confidence interval from $-0.0330$ to $-0.0184$. The co-primary landmark, which excludes participants who died or were censored before 24 months and re-anchors follow-up there, gives a similar $-0.0241$ (95% confidence interval $-0.0369$ to $-0.0114$). The agreement between the two argues against an effect driven by frail adults who are both inactive and near death. The E-value is $3.1$ for the estimate and $2.4$ for the confidence limit nearest the null, the minimum risk-ratio association an unmeasured confounder would need with both activity and mortality, beyond the measured adjustment, to explain the estimate away.

The first act reaches a time-dependent area under the curve of $0.840$ at five years on the held-out test partition, against $0.786$ for an age-only forest scored the same way. Everything besides age adds about five points of discrimination. Validation performance peaks at a minimum node size of 405 within a grid from 5 to 3645, which favors shallow trees, and age outweighs all other predictors combined in permutation importance. Mortality here is close to a smooth function of age. Predicting the outcome well and estimating the effect of changing it are separate problems, and this is what the separation looks like.

The data are observational. The estimate rests on the causal diagram being right, and the diagram is an assumption.

## Design

The estimand is fixed in [`protocol.md`](protocol.md), which was written after an earlier version of the study had produced estimates from the same data. It is the population average treatment effect on the treated at five years, estimated by entropy balancing ([Hainmueller 2012](https://doi.org/10.1093/pan/mpr025)) with the pooled examination weights as sampling weights. Variance comes from Rao-Wu-Yue-Beaumont bootstrap replicate weights that resample primary sampling units within strata, with the balancing model refit in every replicate. The adjustment sets derive from the causal diagram in `R/dag.R`, and a test pins them. The protocol names the sensitivity analyses, which are a ten-year horizon, a smoking positive control, an accidental-death negative control with competing risks, a mediator pair, and an E-value. The negative control uses the 2007 through 2014 cycles, since the public-use mortality file withholds the accident code for later ones.

## Checks and open items

Every interval passes through one replicate construction. The cohort builds twice, once in R and once in DuckDB from the SQL files, and the pipeline stops if four cohort counts diverge between the two.

Three items remain open. Missing family income is handled by complete-case deletion, the exposure is dichotomized at 150 minutes per week, and most of the conditional independencies implied by the causal diagram remain untested against the data. An earlier diagram treated age, education, and income as unrelated. In the cohort, education has a rank correlation of $0.48$ with income and $-0.10$ with age. The diagram now links them, which leaves both adjustment sets unchanged.

## Reproducing

The project is a [`targets`](https://docs.ropensci.org/targets/) pipeline. Intermediate results cache to `_targets/`, and an interrupted run resumes at the first outdated target.

```r
install.packages("renv")
renv::restore()                    # installs the pinned packages from renv.lock
targets::tar_make()                # pulls data, builds everything, renders the report
```

The lockfile pins the package versions used for local runs, recorded under R 4.6.0. Continuous integration installs the current releases of the packages listed in `DESCRIPTION` on R 4.4.2 and renders the published report with them. Pipeline steps whose code and inputs are unchanged come from its cache. The report needs [Quarto](https://quarto.org), and all paths are relative to the project root.

Raw files download once from the Centers for Disease Control and Prevention into `data/raw`. Each download lands in a temporary file and takes its final name only after the transfer completes, which keeps partial files out of the cache.

Three operations draw random numbers, the replicate weights, the data split, and the forest. Their seeds are fixed in `_targets.R`, where the split and the forest share one. The replicate loop runs on all but one of the available cores, or on one core under Windows. Entropy balancing is deterministic, which makes replicate results identical at any worker count. The forest thread count is fixed in `R/scoring.R`, which keeps the summed permutation importance identical between runs. Forest scores can differ slightly between software environments, and the values above come from the published report. A local run on macOS, with different R and package versions, gives $0.839$ where the published report gives $0.840$.

## Outputs

Generated outputs stay out of version control. A run writes tables to `tables/`, figures to `figures/`, the Tableau export to `dashboard/`, the DuckDB mirror to `data/processed/`, and the report to `report.html`. On each push to main, continuous integration runs the pipeline and publishes the report to the `gh-pages` branch. The raw cohort patterns appear on a [Tableau Public dashboard](https://public.tableau.com/app/profile/a.keith/viz/ActivityandMortalityChart/Dashboard1).

## Testing

The tests run offline on synthetic data. A simulated cohort with a closed-form risk difference checks that the estimator recovers it. Fixtures exercise the published sentinel codes for refused and do-not-know answers on every recoding path, and codes outside the published range become missing. A synthetic raw bundle checks the SQL mirror against the R cohort and, written to disk as XPT and fixed-width files, checks the file readers. Further tests pin the adjustment sets, the replicate variance formula, the E-value, the forest partitions and scoring, and every output writer.

The lockfile covers the pipeline packages, and `testthat` installs separately.

```r
renv::install("testthat")
testthat::test_dir("tests/testthat", stop_on_failure = TRUE)
```

## Layout

```
_targets.R        pipeline graph, constants, seeds
protocol.md       the estimand and named sensitivity analyses
R/                functions only, sourced by the pipeline
SQL/              the DuckDB mirror of the cohort build
tests/testthat/   fixtures, estimator, and pipeline tests
report.qmd        report source, rendered by the pipeline
```
