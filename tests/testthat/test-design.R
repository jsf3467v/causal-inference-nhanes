test_that("replicate_design restricts to study rows and is reproducible", {
  frame <- fixture_frame(n = 900)
  a <- replicate_design(frame, 20, seed = 3)
  b <- replicate_design(frame, 20, seed = 3)
  expect_identical(a, b)
  expect_equal(a$row_id, study(frame)$row_id)
  expect_equal(dim(a$weights), c(nrow(study(frame)), 20))
  expect_length(a$rscales, 20)
  expect_gt(a$scale, 0)
  expect_true(all(a$weights >= 0))
})

test_that("replicate_design stops when row_id is not the row position", {
  frame <- fixture_frame(n = 300)
  expect_error(replicate_design(frame[rev(seq_len(nrow(frame))), ], 5, seed = 1))
})

test_that("survey_design carries the pooled weight", {
  frame <- fixture_frame(n = 300)
  expect_equal(as.numeric(stats::weights(survey_design(frame))),
               frame$pooled_weight)
})
