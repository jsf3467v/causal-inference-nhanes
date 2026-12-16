# Derives the analysis frame from the raw bundle. Exposure is leisure-time
# aerobic activity in moderate-equivalent minutes. Sentinel codes for refused
# and do not know map to missing.

guideline_min <- 150

na_high <- function(x, cap) {
  dplyr::if_else(as.numeric(x) >= cap, NA_real_, as.numeric(x))
}

answered_yes <- function(x) dplyr::case_when(x == 1 ~ TRUE, x == 2 ~ FALSE)

exposure <- function(paq) {
  paq |>
    dplyr::transmute(
      SEQN,
      vig_days = na_high(PAQ655, 77), vig_min = na_high(PAD660, 7777),
      mod_days = na_high(PAQ670, 77), mod_min = na_high(PAD675, 7777),
      vig_week = dplyr::case_when(PAQ650 == 2 ~ 0, PAQ650 == 1 ~ vig_days * vig_min),
      mod_week = dplyr::case_when(PAQ665 == 2 ~ 0, PAQ665 == 1 ~ mod_days * mod_min),
      active_min = mod_week + 2 * vig_week,
      met_guideline = as.integer(active_min >= guideline_min)
    ) |>
    dplyr::select(SEQN, active_min, met_guideline)
}

smoking <- function(smq) {
  smq |>
    dplyr::transmute(
      SEQN,
      smoke = dplyr::case_when(
        SMQ020 == 2 ~ "never",
        SMQ020 == 1 & SMQ040 == 3 ~ "former",
        SMQ020 == 1 & SMQ040 %in% c(1, 2) ~ "current"
      )
    )
}

# Any yes counts, and a missing answer matters only when nothing else is yes.
comorbidity <- function(mcq) {
  mcq |>
    dplyr::transmute(
      SEQN,
      prior_disease = as.integer(answered_yes(MCQ160C) | answered_yes(MCQ160F) |
                                   answered_yes(MCQ220))
    )
}

outcome <- function(mort) {
  mort |>
    dplyr::transmute(
      SEQN,
      eligible_mort = as.integer(eligstat == 1),
      died = mortstat,
      follow_months = permth_exm,
      ucod
    )
}

covariates <- function(demo) {
  n_cycles <- dplyr::n_distinct(demo$cycle)
  demo |>
    dplyr::transmute(
      SEQN,
      age = RIDAGEYR,
      sex = dplyr::case_when(RIAGENDR == 1 ~ "male",
                             RIAGENDR == 2 ~ "female"),
      race = factor(RIDRETH1, levels = 1:5,
                    labels = c("Mexican American", "Other Hispanic",
                               "Non-Hispanic White", "Non-Hispanic Black",
                               "Other or multiracial")),
      education = factor(na_high(DMDEDUC2, 7), levels = 1:5,
                         labels = c("Less than 9th grade", "9th to 11th grade",
                                    "High school or GED", "Some college or AA",
                                    "College graduate")),
      income_ratio = INDFMPIR,
      cycle = factor(cycle),
      psu = SDMVPSU, strata = SDMVSTRA,
      pooled_weight = WTMEC2YR / n_cycles
    )
}

analysis_frame <- function(raw) {
  frame <- covariates(raw$demo) |>
    dplyr::left_join(exposure(raw$paq), by = "SEQN") |>
    dplyr::left_join(smoking(raw$smq), by = "SEQN") |>
    dplyr::left_join(comorbidity(raw$mcq), by = "SEQN") |>
    dplyr::left_join(dplyr::transmute(raw$bmx, SEQN, bmi = BMXBMI), by = "SEQN") |>
    dplyr::left_join(outcome(raw$mort), by = "SEQN") |>
    dplyr::mutate(row_id = dplyr::row_number())
  stopifnot(!anyDuplicated(frame$SEQN))
  frame
}
