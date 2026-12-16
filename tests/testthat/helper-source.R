# Sources R/ from the project root, found by walking up to _targets.R, which
# lets the suite run from the root, from tests/testthat, and in continuous
# integration.

project_root <- function(start = ".") {
  path <- normalizePath(start, mustWork = TRUE)
  repeat {
    if (file.exists(file.path(path, "_targets.R"))) return(path)
    parent <- dirname(path)
    if (identical(parent, path)) stop("could not find _targets.R above ", start)
    path <- parent
  }
}

library(survival)
targets::tar_source(file.path(project_root(), "R"))
