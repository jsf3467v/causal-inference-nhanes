test_that("the SQL mirror reproduces the R cohort counts", {
  raw   <- fixture_raw()
  frame <- analysis_frame(raw)
  db    <- file.path(withr::local_tempdir(), "db", "cohort.duckdb")
  out   <- parity_check(frame, raw, file.path(project_root(), "SQL"), db)
  expect_equal(out$check, c("analysis_rows", "study_rows", "met_guideline",
                            "deaths"))
  expect_equal(out$value_sql, out$value_r)
  cohort <- study_cohort(frame)
  expect_equal(out$value_r, c(nrow(frame), nrow(cohort),
                              sum(cohort$met_guideline), sum(cohort$died)))
  expect_true(file.exists(db))
})

test_that("parity_check stops when the two paths diverge", {
  raw   <- fixture_raw(n = 600)
  frame <- analysis_frame(raw)
  frame$died[which(frame$died == 1)[1]] <- 0L
  db <- file.path(withr::local_tempdir(), "cohort.duckdb")
  expect_error(parity_check(frame, raw, file.path(project_root(), "SQL"), db))
})
