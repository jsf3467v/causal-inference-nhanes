# Survey design and replicate weights. The Rao-Wu-Yue-Beaumont rescaled
# bootstrap resamples primary sampling units within strata, which holds for
# strata with two or three units. Replicate weights generate once, restricted
# to study rows, and travel with their design scale.

survey_design <- function(frame) {
  survey::svydesign(ids = ~psu, strata = ~strata, weights = ~pooled_weight,
                    nest = TRUE, data = frame)
}

replicate_design <- function(frame, draws, seed) {
  stopifnot(identical(frame$row_id, seq_len(nrow(frame))))
  set.seed(seed)
  boot <- svrep::as_bootstrap_design(survey_design(frame),
                                     type = "Rao-Wu-Yue-Beaumont",
                                     replicates = draws)
  rows <- study(frame)$row_id
  list(row_id = rows, scale = boot$scale,
       rscales = rep(boot$rscales, length.out = draws),
       weights = stats::weights(boot, type = "analysis")[rows, , drop = FALSE])
}
