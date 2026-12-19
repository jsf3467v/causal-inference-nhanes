# Analysis statistics and tables. Each dataset fits entropy balancing once
# per replicate and reads every horizon from that single fit, and every
# interval passes through replicate_estimate.

arm_colors <- c("#D85A30", "#1D9E75")

rd_stat <- function(adjusters, months) {
  function(dat, sampling) {
    stats::setNames(km_risk(dat, balanced_weights(dat, adjusters, sampling),
                            months)$rd,
                    paste0("rd_", months))
  }
}

# Risk differences at every horizon and the log risk ratio at ratio_months,
# all from one balancing fit.
effect_stat <- function(adjusters, months, ratio_months) {
  stopifnot(length(ratio_months) == 1, ratio_months %in% months)
  function(dat, sampling) {
    risks <- km_risk(dat, balanced_weights(dat, adjusters, sampling), months)
    c(stats::setNames(risks$rd, paste0("rd_", months)),
      log_rr = log(risk_ratio(risks[risks$months == ratio_months, ])))
  }
}

aj_stat <- function(adjusters, months) {
  function(dat, sampling) {
    c(rd = aj_risk(dat, balanced_weights(dat, adjusters, sampling), months,
                   "target")$rd)
  }
}

rd_rows <- function(est, labels, n) {
  rows <- dplyr::filter(est, startsWith(statistic, "rd_"))
  stopifnot(length(labels) %in% c(1, nrow(rows)))
  dplyr::transmute(rows, analysis = labels,
                   months = as.integer(sub("rd_", "", statistic)),
                   n = n, estimate, se, ci_low, ci_high, replicates)
}

negative_table <- function(dat, reps, adjusters, months) {
  replicate_estimate(dat, reps, aj_stat(adjusters, months)) |>
    dplyr::transmute(analysis = "negative_control", months = months,
                     n = nrow(dat), deaths = sum(dat$event == "target" & dat$time <= months),
                     estimate, se, ci_low, ci_high, replicates)
}

# The interval exponentiates from the log scale, which keeps the ratio limits
# positive and respects the skew of a ratio. The limit nearest the null is the
# upper one for a protective ratio, and an interval that crosses one gives 1.
evalue_table <- function(est) {
  row  <- est[est$statistic == "log_rr", ]
  stopifnot(nrow(row) == 1)
  rr   <- exp(c(row$estimate, row$ci_low, row$ci_high))
  near <- if (rr[1] < 1) rr[3] else rr[2]
  tibble::tibble(
    measure = c("risk_ratio", "risk_ratio_ci_low", "risk_ratio_ci_high",
                "e_value_estimate", "e_value_limit"),
    value = c(rr, e_value(rr[1]),
              if ((rr[1] - 1) * (near - 1) <= 0) 1 else e_value(near)))
}

# Kish effective sample size per arm, shown as a diagnostic.
diagnostics_table <- function(dat, fit) {
  w   <- fit$weights * dat$pooled_weight
  ess <- tapply(w, dat$treat, function(x) sum(x)^2 / sum(x^2))
  stopifnot(identical(names(ess), c("0", "1")))
  tibble::tibble(arm = c("control", "treated"),
                 n = as.integer(table(dat$treat)),
                 ess = as.numeric(ess))
}

balance_figure <- function(fit, path) {
  plot <- cobalt::love.plot(fit, binary = "std", thresholds = c(m = 0.1),
                            colors = arm_colors,
                            sample.names = c("Before", "After"))
  figure_file(plot, path, width = 7, height = 5)
}

# Diagnostic propensity score, fit only to display overlap between arms.
overlap_figure <- function(dat, adjusters, path) {
  score <- stats::fitted(stats::glm(stats::reformulate(adjusters, "treat"),
                                    data = dat, family = stats::quasibinomial(),
                                    weights = pooled_weight / mean(pooled_weight),
                                    control = list(maxit = 200)))
  plot <- ggplot2::ggplot(
    tibble::tibble(score = score,
                   arm = factor(dat$treat, 0:1, c("control", "treated"))),
    ggplot2::aes(score, fill = arm)) +
    ggplot2::geom_density(alpha = 0.5, color = NA) +
    ggplot2::scale_fill_manual(values = arm_colors) +
    ggplot2::labs(x = "Propensity score", y = "Density", fill = NULL) +
    ggplot2::theme_minimal(base_size = 13)
  figure_file(plot, path, width = 7, height = 4)
}
