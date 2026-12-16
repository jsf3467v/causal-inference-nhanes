test_that("cohort_flow narrows monotonically to the study cohort", {
  frame <- fixture_frame(n = 900)
  flow  <- cohort_flow(frame)
  expect_equal(flow$n[1], nrow(frame))
  expect_true(all(diff(flow$n) <= 0))
  expect_equal(flow$n[4], nrow(study(frame)))
  expect_equal(flow$n[5], nrow(study_cohort(frame)))
})

test_that("missingness reports the fraction missing, largest first", {
  cohort <- tibble::tibble(age = 1:4, sex = "f", race = "r", education = c("a", NA, NA, "b"),
                           income_ratio = c(1, NA, 2, 3), smoke = "never",
                           prior_disease = 0, bmi = 1, active_min = 0)
  out <- missingness(cohort)
  expect_equal(out$variable[1:2], c("education", "income_ratio"))
  expect_equal(out$fraction_missing[1:2], c(0.5, 0.25))
  expect_equal(nrow(out), 9)
})

test_that("table_one_text describes both arms of the study cohort", {
  out <- table_one_text(fixture_frame(n = 900))
  expect_type(out, "character")
  expect_true(any(grepl("Stratified by met_guideline", out)))
  expect_true(any(grepl("SMD", out)))
})

test_that("minutes_figure writes its file", {
  cohort <- study_cohort(fixture_frame(n = 600))
  path   <- file.path(withr::local_tempdir(), "m.png")
  expect_gt(file.size(minutes_figure(cohort, path)), 0)
})

test_that("dashboard_table keeps the descriptive columns only", {
  cohort <- study_cohort(fixture_frame(n = 300))
  expect_named(dashboard_table(cohort),
               c("age", "sex", "race", "education", "income_ratio", "smoke",
                 "active_min", "met_guideline", "prior_disease", "bmi",
                 "died", "follow_months"))
})
