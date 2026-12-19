# Estimand machinery. One cohort rule, entropy balancing to the treated with
# the pooled survey weight as a sampling weight, weighted survival estimators,
# and one replicate interval used by every analysis.

study <- function(frame) {
  dplyr::filter(frame, age >= 40, eligible_mort == 1,
                !is.na(follow_months), !is.na(died))
}

study_cohort <- function(frame) {
  dplyr::filter(study(frame), !is.na(met_guideline))
}

arm <- function(frame, treat_expr, adjusters, event_expr = died) {
  study(frame) |>
    dplyr::transmute(row_id, pooled_weight, treat = {{ treat_expr }},
                     time = follow_months, event = {{ event_expr }},
                     dplyr::across(dplyr::all_of(adjusters))) |>
    dplyr::filter(!is.na(treat)) |>
    stats::na.omit()
}

# Missing cause codes among decedents count as competing deaths, not as gaps.
cause_event <- function(died, ucod, cause) {
  factor(dplyr::case_when(died == 1 & ucod %in% cause ~ "target",
                          died == 1 ~ "other",
                          .default = "censor"),
         levels = c("censor", "target", "other"))
}

landmark <- function(dat, origin) {
  dat |>
    dplyr::filter(time >= origin) |>
    dplyr::mutate(time = time - origin)
}

entropy_weights <- function(dat, adjusters, sampling) {
  WeightIt::weightit(stats::reformulate(adjusters, "treat"), data = dat,
                     method = "ebal", estimand = "ATT", s.weights = sampling)
}

balanced_weights <- function(dat, adjusters, sampling) {
  entropy_weights(dat, adjusters, sampling)$weights * sampling
}

# Stratum 1 is control and stratum 2 is treated; a single arm stops the fit.
arm_curves <- function(dat, weights) {
  fit <- survival::survfit(survival::Surv(time, event) ~ treat,
                           data = dat, weights = weights)
  stopifnot(identical(names(fit$strata), c("treat=0", "treat=1")))
  fit
}

risk_rows <- function(months, trt, ctrl) {
  tibble::tibble(months = months, risk_treated = trt, risk_control = ctrl,
                 rd = trt - ctrl)
}

km_risk <- function(dat, weights, months) {
  fit  <- arm_curves(dat, weights)
  risk <- function(k) 1 - summary(fit[k], times = months, extend = TRUE)$surv
  risk_rows(months, risk(2), risk(1))
}

# Aalen-Johansen cumulative incidence with other causes as competing events.
aj_risk <- function(dat, weights, months, state) {
  fit  <- arm_curves(dat, weights)
  col  <- match(state, fit$states)
  risk <- function(k) {
    as.numeric(summary(fit[k, ], times = months, extend = TRUE)$pstate[, col])
  }
  risk_rows(months, risk(2), risk(1))
}

risk_ratio <- function(risks) {
  dplyr::if_else(risks$risk_control > 0 & risks$risk_treated > 0,
                 risks$risk_treated / risks$risk_control, NA_real_)
}

e_value <- function(rr) {
  r <- dplyr::if_else(rr < 1, 1 / rr, rr)
  r + sqrt(r * (r - 1))
}

# No estimation step draws a random number, which keeps replicate results
# identical at any worker count.
replicate_cores <- function() {
  if (.Platform$OS.type == "windows") 1L
  else max(1L, parallel::detectCores() - 1L, na.rm = TRUE)
}

replicate_stats <- function(dat, reps, stat, size) {
  idx <- match(dat$row_id, reps$row_id)
  stopifnot(!anyNA(idx))
  one <- function(k) {
    w    <- reps$weights[idx, k]
    keep <- w > 0
    tryCatch(stat(dat[keep, , drop = FALSE], w[keep]),
             error = function(e) rep(NA_real_, size))
  }
  draws <- parallel::mclapply(seq_along(reps$rscales), one,
                              mc.cores = replicate_cores())
  stopifnot(all(vapply(draws, is.numeric, logical(1))), lengths(draws) == size)
  matrix(unlist(draws), nrow = size)
}

# Point estimate from the pooled weight, variance from the replicate design
# scale. The balancing model refits inside every replicate, zero-weight rows
# leave that replicate, and the run stops if more than the allowed share of
# replicates is lost, since selective failures would narrow the interval.
replicate_estimate <- function(dat, reps, stat, floor = 0.95) {
  point <- stat(dat, dat$pooled_weight)
  draws <- replicate_stats(dat, reps, stat, length(point))
  ok    <- colSums(is.na(draws)) == 0
  stopifnot(mean(ok) >= floor)
  dev <- (draws[, ok, drop = FALSE] - point)^2
  se  <- sqrt(reps$scale * as.vector(dev %*% reps$rscales[ok]) / mean(ok))
  z   <- stats::qnorm(0.975)
  pt  <- unname(point)
  tibble::tibble(statistic = names(point), estimate = pt, se = se,
                 ci_low = pt - z * se, ci_high = pt + z * se,
                 replicates = sum(ok))
}
