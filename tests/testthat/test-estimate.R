# The simulated cohort has a closed-form risk difference among the treated.

test_that("the estimator recovers the closed-form ATT risk difference", {
  set.seed(7)
  n  <- 20000
  x  <- stats::rbinom(n, 1, 0.5)
  tr <- stats::rbinom(n, 1, stats::plogis(-0.4 + 0.9 * x))
  h  <- 0.004 * exp(log(2) * tr + log(1.6) * x)
  t_true <- stats::rexp(n, h)
  dat <- tibble::tibble(treat = tr, time = pmin(t_true, 120),
                        event = as.integer(t_true <= 120),
                        x = x, pooled_weight = 1)
  risk  <- function(tr_, x_) 1 - exp(-0.004 * exp(log(2) * tr_ + log(1.6) * x_) * 60)
  px1   <- stats::plogis(0.5) / (stats::plogis(0.5) + stats::plogis(-0.4))
  truth <- px1 * (risk(1, 1) - risk(0, 1)) + (1 - px1) * (risk(1, 0) - risk(0, 0))
  fit <- entropy_weights(dat, "x", dat$pooled_weight)
  est <- km_risk(dat, fit$weights * dat$pooled_weight, 60)$rd
  expect_lt(abs(est - truth), 0.02)
})

test_that("risk_ratio returns missing when either arm risk is zero", {
  risks <- tibble::tibble(risk_treated = c(0.2, 0.2, 0),
                          risk_control = c(0.1, 0, 0.1))
  expect_equal(risk_ratio(risks), c(2, NA_real_, NA_real_))
})

test_that("cause_event counts decedents with missing cause codes as competing", {
  ev <- cause_event(died = c(1, 1, 1, 0), ucod = c("004", "010", NA, NA),
                    cause = "004")
  expect_equal(as.character(ev), c("target", "other", "other", "censor"))
})

test_that("aj_risk reads the cumulative incidence of the target state", {
  dat <- tibble::tibble(
    treat = rep(0:1, each = 4),
    time  = c(10, 20, 30, 40, 10, 20, 30, 40),
    event = factor(c("target", "other", "censor", "censor",
                     "other", "other", "censor", "censor"),
                   levels = c("censor", "target", "other")))
  out <- aj_risk(dat, rep(1, 8), 60, "target")
  expect_equal(out$risk_control, 0.25)
  expect_equal(out$risk_treated, 0)
  expect_equal(out$rd, -0.25)
})

test_that("landmark re-anchors follow-up at the origin", {
  dat <- tibble::tibble(time = c(10, 24, 30), event = c(1, 0, 1))
  out <- landmark(dat, 24)
  expect_equal(out$time, c(0, 6))
})

test_that("replicate_estimate matches the design variance and is reproducible", {
  set.seed(11)
  dat  <- tibble::tibble(row_id = 1:200, x = stats::rnorm(200),
                         pooled_weight = 1)
  reps <- list(row_id = 1:200, scale = 1 / 40, rscales = rep(1, 40),
               weights = matrix(stats::rexp(200 * 40), nrow = 200))
  stat <- function(d, w) c(mean = stats::weighted.mean(d$x, w))
  a <- replicate_estimate(dat, reps, stat)
  b <- replicate_estimate(dat, reps, stat)
  expect_equal(a, b)
  expect_equal(a$estimate, mean(dat$x))
  expect_equal(a$replicates, 40L)
  draws <- apply(reps$weights, 2, function(w) stats::weighted.mean(dat$x, w))
  expect_equal(a$se, sqrt(mean((draws - mean(dat$x))^2)))
  expect_lt(a$ci_low, a$estimate)
  expect_gt(a$ci_high, a$estimate)
})

test_that("replicate_estimate returns one row per named statistic", {
  dat  <- tibble::tibble(row_id = 1:50, x = stats::rnorm(50), pooled_weight = 1)
  reps <- list(row_id = 1:50, scale = 1 / 10, rscales = rep(1, 10),
               weights = matrix(stats::rexp(50 * 10), nrow = 50))
  stat <- function(d, w) c(mean = stats::weighted.mean(d$x, w),
                           total = sum(d$x * w))
  out <- replicate_estimate(dat, reps, stat)
  expect_equal(out$statistic, c("mean", "total"))
  expect_equal(out$estimate, c(mean(dat$x), sum(dat$x)))
})

test_that("replicate_estimate stops when too many replicates are lost", {
  dat <- tibble::tibble(row_id = 1:10, x = stats::rnorm(10), pooled_weight = 1)
  w   <- matrix(1, 10, 20)
  w[, 1:3] <- 0
  reps <- list(row_id = 1:10, scale = 1 / 20, rscales = rep(1, 20), weights = w)
  stat <- function(d, w) c(mean = stats::weighted.mean(d$x, w))
  expect_error(replicate_estimate(dat, reps, stat))
})

test_that("study_cohort adds the known-exposure rule to study", {
  frame <- fixture_frame(n = 600)
  out   <- study_cohort(frame)
  expect_equal(out, dplyr::filter(study(frame), !is.na(met_guideline)))
  expect_false(anyNA(out$met_guideline))
})

test_that("arm drops rows with a missing treatment or adjuster", {
  frame <- fixture_frame(n = 900)
  adj   <- c("age", "income_ratio", "education")
  out   <- arm(frame, met_guideline, adj)
  expect_named(out, c("row_id", "pooled_weight", "treat", "time", "event", adj))
  expect_false(anyNA(out))
  keep <- study_cohort(frame)
  expect_equal(nrow(out),
               sum(stats::complete.cases(keep[c(adj, "pooled_weight")])))
})

test_that("arm_curves stops when an arm is absent", {
  dat <- tibble::tibble(treat = c(0, 0, 0), time = 1:3, event = c(1, 0, 1))
  expect_error(arm_curves(dat, rep(1, 3)))
})

test_that("km_risk reads one minus Kaplan-Meier in each arm", {
  dat <- tibble::tibble(treat = rep(0:1, each = 4), time = rep(c(10, 20, 30, 40), 2),
                        event = c(1, 1, 0, 0, 1, 0, 0, 0))
  out <- km_risk(dat, rep(1, 8), c(15, 60))
  expect_equal(out$risk_control, c(0.25, 0.5))
  expect_equal(out$risk_treated, c(0.25, 0.25))
  expect_equal(out$rd, c(0, -0.25))
})

test_that("km_risk applies case weights", {
  dat <- tibble::tibble(treat = rep(0:1, each = 2), time = c(10, 20, 10, 20),
                        event = c(1, 0, 1, 0))
  out <- km_risk(dat, c(3, 1, 1, 1), 60)
  expect_equal(out$risk_control, 0.75)
  expect_equal(out$risk_treated, 0.5)
})

test_that("entropy balancing matches control means to the treated means", {
  set.seed(5)
  dat <- tibble::tibble(x = stats::rnorm(800), treat = stats::rbinom(800, 1, 0.4))
  dat$x <- dat$x + dat$treat
  s <- stats::runif(800, 1, 3)
  w <- balanced_weights(dat, "x", s)
  expect_equal(stats::weighted.mean(dat$x[dat$treat == 0], w[dat$treat == 0]),
               stats::weighted.mean(dat$x[dat$treat == 1], s[dat$treat == 1]),
               tolerance = 1e-4)
  expect_equal(unname(w[dat$treat == 1]), s[dat$treat == 1])
})

test_that("e_value matches the closed form on both sides of the null", {
  expect_equal(e_value(2), 2 + sqrt(2))
  expect_equal(e_value(0.5), e_value(2))
  expect_equal(e_value(1), 1)
})

test_that("replicate_cores returns at least one worker", {
  expect_gte(replicate_cores(), 1L)
})

test_that("replicate_estimate stops on rows absent from the replicates", {
  dat  <- tibble::tibble(row_id = 1:5, x = 1:5, pooled_weight = 1)
  reps <- list(row_id = 2:6, scale = 1, rscales = rep(1, 3),
               weights = matrix(1, 5, 3))
  expect_error(replicate_estimate(dat, reps, function(d, w) c(m = mean(d$x))))
})

test_that("replicate_estimate drops zero-weight rows inside a replicate", {
  dat  <- tibble::tibble(row_id = 1:4, x = c(1, 2, 3, 100), pooled_weight = 1)
  w    <- matrix(1, 4, 20)
  w[4, ] <- 0
  reps <- list(row_id = 1:4, scale = 1 / 20, rscales = rep(1, 20), weights = w)
  out  <- replicate_estimate(dat, reps, function(d, w) c(n = nrow(d)))
  expect_equal(out$estimate, 4)
  expect_equal(out$se, 1)
})

test_that("replicate_estimate rescales the variance for lost replicates", {
  dat  <- tibble::tibble(row_id = 1:3, pooled_weight = 1)
  w    <- rbind(1, 1, 1 + seq_len(40) / 100)
  reps <- list(row_id = 1:3, scale = 1 / 40, rscales = rep(1, 40), weights = w)
  stat <- function(d, w) {
    if (w[3] > 1.385) stop("lost")
    c(total = sum(w))
  }
  out <- replicate_estimate(dat, reps, stat)
  dev <- (colSums(w) - 3)^2
  expect_equal(out$replicates, 38L)
  expect_equal(out$se, sqrt(mean(dev[1:38])))
})
