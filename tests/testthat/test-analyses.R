balanced_fixture <- function() {
  frame <- fixture_frame()
  adj   <- c("age", "sex", "income_ratio")
  list(dat = arm(frame, met_guideline, adj), adj = adj, frame = frame)
}

test_that("rd_stat and effect_stat name every horizon from one fit", {
  f  <- balanced_fixture()
  rd <- rd_stat(f$adj, c(60, 120))(f$dat, f$dat$pooled_weight)
  ef <- effect_stat(f$adj, c(60, 120), 60)(f$dat, f$dat$pooled_weight)
  expect_named(rd, c("rd_60", "rd_120"))
  expect_named(ef, c("rd_60", "rd_120", "log_rr"))
  expect_equal(ef[1:2], rd)
  risks <- km_risk(f$dat, balanced_weights(f$dat, f$adj, f$dat$pooled_weight), 60)
  expect_equal(unname(ef["log_rr"]),
               log(risks$risk_treated / risks$risk_control))
})

test_that("effect_stat stops on a ratio horizon outside the horizons", {
  expect_error(effect_stat("age", 60, 120))
  expect_error(effect_stat("age", c(60, 120), c(60, 120)))
})

test_that("aj_stat returns one named risk difference", {
  f   <- balanced_fixture()
  dat <- arm(f$frame, met_guideline, f$adj, cause_event(died, ucod, "004"))
  out <- aj_stat(f$adj, 60)(dat, dat$pooled_weight)
  expect_named(out, "rd")
  expect_true(is.finite(out))
})

test_that("rd_rows labels risk differences and skips other statistics", {
  est <- tibble::tibble(statistic = c("rd_60", "rd_120", "log_rr"),
                        estimate = 1:3, se = 1, ci_low = 0, ci_high = 2,
                        replicates = 10L)
  out <- rd_rows(est, c("a", "b"), 50)
  expect_equal(out$analysis, c("a", "b"))
  expect_equal(out$months, c(60L, 120L))
  expect_equal(rd_rows(est, "a", 50)$analysis, c("a", "a"))
  expect_error(rd_rows(est, c("a", "b", "c"), 50))
})

test_that("the pipeline statistics run through the survey replicates", {
  f    <- balanced_fixture()
  reps <- replicate_design(f$frame, 20, seed = 9)
  est  <- replicate_estimate(f$dat, reps, rd_stat(f$adj, 60))
  expect_equal(est$replicates, 20L)
  expect_gt(est$se, 0)
  acc <- arm(f$frame, met_guideline, f$adj, cause_event(died, ucod, "004"))
  neg <- negative_table(acc, reps, f$adj, 60)
  expect_named(neg, c("analysis", "months", "n", "deaths", "estimate", "se",
                      "ci_low", "ci_high", "replicates"))
  expect_equal(neg$deaths, sum(acc$event == "target" & acc$time <= 60))
})

test_that("evalue_table exponentiates the log ratio interval", {
  est <- tibble::tibble(statistic = "log_rr", estimate = log(0.8),
                        se = 0.1, ci_low = log(0.7), ci_high = log(0.9),
                        replicates = 500L)
  out <- evalue_table(est)
  value <- function(m) out$value[out$measure == m]
  expect_equal(value("risk_ratio"), 0.8)
  expect_equal(value("risk_ratio_ci_low"), 0.7)
  expect_equal(value("risk_ratio_ci_high"), 0.9)
  expect_equal(value("e_value_estimate"), e_value(0.8))
  expect_equal(value("e_value_limit"), e_value(0.9))
})

test_that("evalue_table uses the lower limit for a harmful ratio", {
  est <- tibble::tibble(statistic = "log_rr", estimate = log(1.5),
                        ci_low = log(1.2), ci_high = log(1.9))
  out <- evalue_table(est)
  expect_equal(out$value[out$measure == "e_value_limit"], e_value(1.2))
})

test_that("evalue_table gives a limit of one when the interval crosses the null", {
  est <- tibble::tibble(statistic = "log_rr", estimate = log(0.9),
                        ci_low = log(0.7), ci_high = log(1.1))
  expect_equal(evalue_table(est)$value[5], 1)
})

test_that("evalue_table stops without exactly one log ratio row", {
  expect_error(evalue_table(tibble::tibble(statistic = "rd_60", estimate = 0,
                                           ci_low = 0, ci_high = 0)))
})

test_that("diagnostics_table reports the Kish effective size per arm", {
  dat <- tibble::tibble(treat = c(0, 0, 1, 1), pooled_weight = c(1, 1, 2, 2))
  out <- diagnostics_table(dat, list(weights = c(1, 3, 1, 1)))
  expect_equal(out$arm, c("control", "treated"))
  expect_equal(out$n, c(2L, 2L))
  expect_equal(out$ess, c(16 / 10, 2))
})

test_that("balance_figure and overlap_figure write their files", {
  f   <- balanced_fixture()
  fit <- entropy_weights(f$dat, f$adj, f$dat$pooled_weight)
  dir <- withr::local_tempdir()
  expect_gt(file.size(balance_figure(fit, file.path(dir, "b.png"))), 0)
  expect_gt(file.size(overlap_figure(f$dat, f$adj, file.path(dir, "o.png"))), 0)
})
