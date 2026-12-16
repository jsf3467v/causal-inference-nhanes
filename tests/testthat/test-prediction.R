test_that("forest_partitions splits 70/15/15 without overlap", {
  md    <- tibble::tibble(id = 1:1000, event = rep(0:1, c(800, 200)))
  set.seed(1)
  parts <- forest_partitions(md)
  sizes <- vapply(parts, nrow, integer(1))
  expect_equal(sum(sizes), 1000)
  expect_equal(unname(sizes / 1000), c(0.70, 0.15, 0.15), tolerance = 0.01)
  expect_length(Reduce(intersect, lapply(parts, `[[`, "id")), 0)
  expect_equal(vapply(parts, function(p) mean(p$event), numeric(1)),
               c(train = 0.2, valid = 0.2, test = 0.2), tolerance = 0.02)
})

test_that("forest_recipe learns imputation from the training rows only", {
  train <- tibble::tibble(age = c(40, 50, NA), sex = c("m", "f", NA))
  rec   <- forest_recipe(train, c("age", "sex"))
  test  <- tibble::tibble(age = c(NA, 90), sex = c("f", "m"),
                          time = c(5, 6), event = c(0, 1))
  out <- forest_matrix(rec, test)
  expect_equal(out$age, c(45, 90))
  expect_equal(out$time, c(5, 6))
  expect_equal(out$event, c(0, 1))
})

test_that("forest_risk is zero before the first death and rises after", {
  set.seed(2)
  dat <- tibble::tibble(x = stats::rnorm(300), time = stats::rexp(300, 0.02) + 5,
                        event = 1)
  fit <- grow_forest(dat, 20, seed = 1)
  expect_equal(forest_risk(fit, dat, 1), rep(0, 300))
  risk <- forest_risk(fit, dat, 60)
  expect_true(all(risk > 0 & risk <= 1))
})

test_that("forest_risk scores a stored forest in a session without ranger", {
  set.seed(3)
  dat  <- tibble::tibble(x = stats::rnorm(200), time = stats::rexp(200, 0.02),
                         event = 1)
  path <- withr::local_tempfile(fileext = ".rds")
  saveRDS(list(fit = grow_forest(dat, 20, seed = 1), dat = dat), path)
  risk <- callr::r(function(root, path) {
    targets::tar_source(file.path(root, "R"))
    stored <- readRDS(path)
    forest_risk(stored$fit, stored$dat, 30)
  }, args = list(root = project_root(), path = path))
  expect_length(risk, 200)
})

test_that("auroc_horizon stops on an unscorable horizon", {
  expect_error(auroc_horizon(c(1, 2, 3), c(0, 0, 0), c(0.1, 0.2, 0.3), 2))
})

test_that("predictor_of maps dummy columns back to their predictor", {
  expect_equal(predictor_of(c("age", "income_ratio", "race_Other.Hispanic",
                              "smoke_unknown", "sex_male", "prior_disease")),
               c("age", "income_ratio", "race", "smoke", "sex", "prior_disease"))
  expect_error(predictor_of("height"))
})

test_that("forest_bundle tunes once, scores the test partition, and repeats", {
  frame <- fixture_frame()
  a <- forest_bundle(frame, 60, seed = 4)
  b <- forest_bundle(frame, 60, seed = 4)
  expect_equal(a$tuning, b$tuning)
  expect_equal(sum(a$tuning$chosen), 1)
  expect_equal(a$node_size, a$tuning$min_node_size[a$tuning$chosen])
  expect_equal(nrow(a$test), nrow(a$test_age))
  expect_equal(names(a$test_age), c("age", "time", "event"))
  n <- nrow(study_cohort(frame))
  expect_equal(nrow(a$test), round(n * 0.15), tolerance = 0.05)
  scores <- forest_scores(a, 60)
  expect_equal(scores$metric, c("auroc_full", "auroc_age_only", "c_index_oob"))
  expect_true(all(scores$value > 0 & scores$value < 1))
  expect_equal(scores, forest_scores(b, 60))
  dir <- withr::local_tempdir()
  expect_gt(file.size(calibration_figure(a, 60, file.path(dir, "c.png"))), 0)
  expect_gt(file.size(importance_figure(a, file.path(dir, "i.png"))), 0)
  expect_gt(file.size(roc_figure(a, 60, file.path(dir, "r.png"))), 0)
})

test_that("observed_risk is one minus Kaplan-Meier", {
  expect_equal(observed_risk(c(10, 20, 30, 40), c(1, 0, 1, 0), 35), 1 - 0.75 * 0.5)
})
