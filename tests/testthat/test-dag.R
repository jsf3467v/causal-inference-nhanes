# The adjustment sets are derived, which makes this pin the place where an
# accidental edit to the diagram surfaces before it reaches an estimate.

test_that("the diagram derives the expected adjustment sets", {
  dag <- study_dag()
  expect_equal(adjustment_set(dag, "activity"),
               c("age", "cycle", "education", "income_ratio", "prior_disease",
                 "race", "sex", "smoke"))
  expect_equal(adjustment_set(dag, "smoke"),
               c("age", "cycle", "education", "income_ratio", "race", "sex"))
})

test_that("no adjustment set contains a descendant of its exposure", {
  dag <- study_dag()
  for (x in c("activity", "smoke")) {
    expect_length(intersect(adjustment_set(dag, x),
                            dagitty::descendants(dag, x)), 0)
  }
})

test_that("dag_figure writes the figure", {
  path <- file.path(withr::local_tempdir(), "fig", "dag.png")
  expect_equal(dag_figure(study_dag(), path), path)
  expect_gt(file.size(path), 0)
})
