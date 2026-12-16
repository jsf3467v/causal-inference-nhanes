# Act 1. A random survival forest for time to death, fit on each person's
# real follow-up rather than a censored five-year label. Body mass index is a
# predictor here and a mediator in Act 2.
#
# Three partitions stratified on the event indicator. The node size is tuned
# on the validation partition, the final forest refits on training plus
# validation, and the test partition is read once. Tuning and final scoring
# share the definitions in R/scoring.R.

forest_predictors <- c("age", "sex", "race", "education", "income_ratio",
                       "smoke", "prior_disease", "bmi")

forest_node_sizes <- c(5L, 15L, 45L, 135L, 405L, 1215L, 3645L)

forest_data <- function(frame) {
  study_cohort(frame) |>
    dplyr::transmute(time = follow_months, event = died,
                     dplyr::across(dplyr::all_of(forest_predictors)))
}

forest_partitions <- function(md) {
  first <- rsample::initial_split(md, prop = 0.70, strata = event)
  rest  <- rsample::initial_split(rsample::testing(first), prop = 0.50,
                                  strata = event)
  list(train = rsample::training(first), valid = rsample::training(rest),
       test = rsample::testing(rest))
}

# Imputation and dummy coding learn from the training rows only.
forest_recipe <- function(train, vars) {
  spec <- recipes::recipe(~ ., data = train[vars]) |>
    recipes::step_impute_median(recipes::all_numeric_predictors()) |>
    recipes::step_unknown(recipes::all_nominal_predictors()) |>
    recipes::step_dummy(recipes::all_nominal_predictors()) |>
    recipes::step_zv(recipes::all_predictors())
  recipes::prep(spec, training = train[vars])
}

forest_matrix <- function(rec, part) {
  dplyr::mutate(recipes::bake(rec, part), time = part$time, event = part$event)
}

grow_forest <- function(dat, node_size, seed, importance = "none") {
  ranger::ranger(survival::Surv(time, event) ~ ., data = dat,
                 num.trees = 500, min.node.size = node_size,
                 importance = importance, seed = seed,
                 num.threads = forest_threads)
}

node_tuning <- function(train, valid, months, seed) {
  scored <- vapply(forest_node_sizes, function(size) {
    fit <- grow_forest(train, size, seed)
    auroc_horizon(valid$time, valid$event, forest_risk(fit, valid, months),
                  months)
  }, numeric(1))
  tibble::tibble(min_node_size = forest_node_sizes, auroc_validation = scored,
                 chosen = seq_along(scored) == which.max(scored))
}

# The age-only forest is the reference that the full model has to beat, grown
# with the same node size and scored through the same function.
forest_bundle <- function(frame, months, seed) {
  set.seed(seed)
  parts <- forest_partitions(forest_data(frame))
  fits  <- lapply(list(full = forest_predictors, age = "age"), function(vars) {
    rec <- forest_recipe(parts$train, vars)
    lapply(parts, function(part) forest_matrix(rec, part))
  })
  tuning <- node_tuning(fits$full$train, fits$full$valid, months, seed)
  best   <- tuning$min_node_size[tuning$chosen]
  fit_on <- function(m) dplyr::bind_rows(m$train, m$valid)
  list(forest = grow_forest(fit_on(fits$full), best, seed, "permutation"),
       forest_age = grow_forest(fit_on(fits$age), best, seed),
       node_size = best, tuning = tuning,
       test = fits$full$test, test_age = fits$age$test)
}

forest_scores <- function(bundle, months) {
  score <- function(fit, test) {
    auroc_horizon(test$time, test$event, forest_risk(fit, test, months), months)
  }
  tibble::tibble(metric = c("auroc_full", "auroc_age_only", "c_index_oob"),
                 value = c(score(bundle$forest, bundle$test),
                           score(bundle$forest_age, bundle$test_age),
                           1 - bundle$forest$prediction.error))
}

# Observed risk in a slice of the test partition, one minus Kaplan-Meier,
# which accounts for censoring.
observed_risk <- function(time, event, months) {
  fit <- survival::survfit(survival::Surv(time, event) ~ 1)
  1 - summary(fit, times = months, extend = TRUE)$surv
}

calibration_figure <- function(bundle, months, path) {
  points <- tibble::tibble(risk = forest_risk(bundle$forest, bundle$test, months),
                           time = bundle$test$time,
                           event = bundle$test$event) |>
    dplyr::mutate(bin = dplyr::ntile(risk, 10)) |>
    dplyr::group_by(bin) |>
    dplyr::summarise(predicted = mean(risk),
                     observed = observed_risk(time, event, months),
                     .groups = "drop")
  plot <- ggplot2::ggplot(points, ggplot2::aes(predicted, observed)) +
    ggplot2::geom_abline(linetype = 2, color = "grey60") +
    ggplot2::geom_line(color = arm_colors[2], linewidth = 1) +
    ggplot2::geom_point(color = arm_colors[2], size = 3) +
    ggplot2::labs(x = "Mean predicted risk", y = "Observed mortality") +
    ggplot2::theme_minimal(base_size = 13)
  figure_file(plot, path, width = 5, height = 5)
}

# Maps each design-matrix column back to the predictor it came from.
predictor_of <- function(columns) {
  hit <- outer(columns, forest_predictors, `==`) |
    outer(columns, paste0(forest_predictors, "_"), startsWith)
  stopifnot(rowSums(hit) == 1)
  forest_predictors[max.col(hit)]
}

# Permutation importance summed over each predictor's dummy columns.
importance_figure <- function(bundle, path) {
  imp <- bundle$forest$variable.importance
  grouped <- tibble::tibble(group = predictor_of(names(imp)),
                            importance = as.numeric(imp)) |>
    dplyr::summarise(importance = sum(importance), .by = group)
  plot <- ggplot2::ggplot(grouped,
                          ggplot2::aes(stats::reorder(group, importance),
                                       importance, fill = importance)) +
    ggplot2::geom_col(width = 0.7) +
    ggplot2::scale_fill_viridis_c(option = "D", guide = "none") +
    ggplot2::coord_flip() +
    ggplot2::labs(x = NULL, y = "Permutation importance") +
    ggplot2::theme_minimal(base_size = 13)
  figure_file(plot, path, width = 7, height = 5)
}

roc_figure <- function(bundle, months, path) {
  scored <- timeROC::timeROC(T = bundle$test$time, delta = bundle$test$event,
                             marker = forest_risk(bundle$forest, bundle$test,
                                                  months),
                             cause = 1, times = months)
  col   <- match(months, scored$times)
  curve <- tibble::tibble(fpr = scored$FP[, col], tpr = scored$TP[, col])
  plot <- ggplot2::ggplot(curve, ggplot2::aes(fpr, tpr)) +
    ggplot2::geom_abline(linetype = 2, color = "grey60") +
    ggplot2::geom_line(color = "#1D6FB8", linewidth = 1) +
    ggplot2::coord_equal() +
    ggplot2::labs(x = "False positive rate", y = "True positive rate") +
    ggplot2::theme_minimal(base_size = 13)
  figure_file(plot, path, width = 5, height = 5)
}
