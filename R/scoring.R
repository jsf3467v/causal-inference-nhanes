# One scoring definition shared by the tuning stage and the final evaluation
# keeps the numbers comparable. A fixed thread count keeps the summed
# permutation importance identical between runs.

forest_threads <- 2L

auroc_horizon <- function(time, event, risk, months) {
  scored <- timeROC::timeROC(T = time, delta = event, marker = risk,
                             cause = 1, times = months)
  auc <- unname(scored$AUC[match(months, scored$times)])
  stopifnot(is.finite(auc))
  auc
}

# A forest read back from the targets store dispatches predict only once
# ranger is loaded.
forest_risk <- function(forest, baked, months) {
  loadNamespace("ranger")
  pred <- stats::predict(forest, baked, num.threads = forest_threads)
  step <- findInterval(months, pred$unique.death.times)
  if (step == 0) rep(0, nrow(baked)) else 1 - pred$survival[, step]
}
