# A synthetic raw bundle with the NHANES column layout, sentinel codes, two
# primary sampling units in each of three strata per cycle, and a mortality
# file where risk rises with age and falls with activity.

fixture_raw <- function(n = 3000, seed = 1) {
  set.seed(seed)
  seqn <- seq_len(n)
  cyc  <- rep_len(cycles$cycle, n)
  age  <- sample(20:85, n, TRUE)
  vig  <- stats::rbinom(n, 1, stats::plogis(1 - age / 40))
  tag  <- function(tbl) dplyr::mutate(tibble::tibble(SEQN = seqn, tbl), cycle = cyc)
  list(demo = tag(fixture_demo(n, age, cyc)), paq = tag(fixture_paq(n, vig)),
       smq = tag(fixture_smq(n)), mcq = tag(fixture_mcq(n)),
       bmx = tag(tibble::tibble(BMXBMI = dplyr::if_else(
         stats::runif(n) < 0.03, NA, round(stats::rnorm(n, 28, 5), 1)))),
       mort = fixture_mort(seqn, age, vig))
}

pick <- function(n, x, p = NULL) sample(x, n, TRUE, prob = p)

# Mostly valid answers with a two percent share of the last, sentinel, code.
rare <- function(x) c(rep(0.98 / (length(x) - 1), length(x) - 1), 0.02)

fixture_demo <- function(n, age, cyc) {
  tibble::tibble(
    RIDAGEYR = age, RIAGENDR = pick(n, 1:2), RIDRETH1 = pick(n, 1:5),
    DMDEDUC2 = pick(n, c(1:5, 7, 9), c(rep(0.19, 5), 0.03, 0.02)),
    INDFMPIR = dplyr::if_else(stats::runif(n) < 0.08, NA,
                              round(stats::runif(n, 0, 5), 2)),
    WTMEC2YR = stats::runif(n, 2000, 30000),
    SDMVPSU = rep_len(rep(1:2, each = 6), n),
    SDMVSTRA = match(cyc, cycles$cycle) * 10 + rep_len(rep(1:3, each = 12), n))
}

fixture_paq <- function(n, vig) {
  tibble::tibble(
    PAQ650 = dplyr::if_else(vig == 1, 1, pick(n, c(2, 9), c(0.98, 0.02))),
    PAQ655 = dplyr::if_else(PAQ650 == 1, pick(n, c(1:7, 77), rare(1:8)), NA),
    PAD660 = dplyr::if_else(PAQ650 == 1, pick(n, c(10, 20, 30, 60, 7777), rare(1:5)), NA),
    PAQ665 = pick(n, c(1, 2, 7), c(0.5, 0.49, 0.01)),
    PAQ670 = dplyr::if_else(PAQ665 == 1, pick(n, c(1:7, 99), rare(1:8)), NA),
    PAD675 = dplyr::if_else(PAQ665 == 1, pick(n, c(10, 30, 45, 60, 9999), rare(1:5)), NA))
}

fixture_smq <- function(n) {
  tibble::tibble(SMQ020 = pick(n, c(1, 2, 7), c(0.45, 0.53, 0.02)),
                 SMQ040 = dplyr::if_else(SMQ020 == 1, pick(n, c(1, 2, 3, 9)), NA))
}

fixture_mcq <- function(n) {
  tibble::tibble(MCQ160C = pick(n, c(1, 2, 9), c(0.1, 0.88, 0.02)),
                 MCQ160F = pick(n, c(1, 2, 7), c(0.05, 0.94, 0.01)),
                 MCQ220  = pick(n, c(1, 2, 9), c(0.1, 0.89, 0.01)))
}

fixture_mort <- function(seqn, age, vig) {
  n        <- length(seqn)
  eligible <- age >= 18 & stats::runif(n) > 0.01
  exam     <- eligible & stats::runif(n) > 0.04
  t_death  <- stats::rexp(n, 0.0008 * exp(0.05 * (age - 40) - 0.5 * vig))
  t_cens   <- sample(15:150, n, TRUE)
  died     <- as.integer(t_death <= t_cens)
  tibble::tibble(
    SEQN = seqn,
    eligstat = dplyr::if_else(eligible, 1L, sample(2:3, n, TRUE)),
    mortstat = dplyr::if_else(eligible, died, NA_integer_),
    ucod = dplyr::if_else(eligible & died == 1,
                          sprintf("%03d", sample(1:10, n, TRUE)), NA),
    permth_exm = dplyr::if_else(exam,
                                as.integer(floor(pmin(t_death, t_cens))), NA))
}

fixture_frame <- function(...) analysis_frame(fixture_raw(...))

# Writes the bundle as the cached raw files, which lets the readers run offline.
fixture_files <- function(raw, dir) {
  out <- file.path(dir, "data", "raw")
  dir.create(out, recursive = TRUE)
  stems <- c(demo = "DEMO", paq = "PAQ", smq = "SMQ", mcq = "MCQ", bmx = "BMX")
  for (k in names(stems)) for (i in seq_len(nrow(cycles))) {
    part <- dplyr::filter(raw[[k]], cycle == cycles$cycle[i])
    haven::write_xpt(dplyr::select(part, -cycle),
                     file.path(out, paste0(stems[k], "_", cycles$suffix[i], ".XPT")))
  }
  cyc <- rep_len(cycles$cycle, nrow(raw$mort))
  for (c in cycles$cycle) {
    writeLines(fwf_lines(raw$mort[cyc == c, ]),
               file.path(out, paste0("NHANES_", gsub("-", "_", c),
                                     "_MORT_2019_PUBLIC.dat")))
  }
}

fwf_lines <- function(m) {
  field <- function(x, width) {
    formatC(dplyr::if_else(is.na(x), ".", as.character(x)), width = width)
  }
  paste0(formatC(m$SEQN, width = -6), strrep(" ", 8),
         field(m$eligstat, 1), field(m$mortstat, 1),
         formatC(dplyr::coalesce(m$ucod, ""), width = 3), strrep(" ", 26),
         field(m$permth_exm, 3))
}
