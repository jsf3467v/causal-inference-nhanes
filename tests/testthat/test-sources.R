test_that("local_copy downloads once and leaves no partial file", {
  dir <- withr::local_tempdir()
  src <- file.path(dir, "src.txt")
  writeLines("v1", src)
  dest <- file.path(dir, "cache", "copy.txt")
  url  <- paste0("file://", src)
  expect_equal(local_copy(url, dest), dest)
  writeLines("v2", src)
  local_copy(url, dest)
  expect_equal(readLines(dest), "v1")
  expect_error(suppressWarnings(
    local_copy(paste0("file://", file.path(dir, "absent")),
               file.path(dir, "cache", "absent.txt"))))
  expect_equal(sort(list.files(file.path(dir, "cache"))), "copy.txt")
})

test_that("raw_bundle reads every cached table and the fixed-width layout", {
  raw <- fixture_raw(n = 120)
  dir <- withr::local_tempdir()
  fixture_files(raw, dir)
  withr::local_dir(dir)
  out <- raw_bundle()
  expect_named(out, names(raw))
  for (k in c("demo", "paq", "smq", "mcq", "bmx")) {
    expect_equal(nrow(out[[k]]), nrow(raw[[k]]))
    expect_equal(as.data.frame(dplyr::arrange(out[[k]], SEQN)),
                 as.data.frame(raw[[k]]), ignore_attr = TRUE, tolerance = 1e-6)
  }
  mort <- dplyr::arrange(out$mort, SEQN)
  expect_equal(mort$eligstat, raw$mort$eligstat)
  expect_equal(mort$mortstat, raw$mort$mortstat)
  expect_equal(mort$ucod, raw$mort$ucod)
  expect_equal(mort$permth_exm, raw$mort$permth_exm)
})

test_that("nhanes_table stops on a column absent from the file", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "data", "raw"), recursive = TRUE)
  haven::write_xpt(tibble::tibble(SEQN = 1, BMXBMI = 25),
                   file.path(dir, "data", "raw", "BMX_E.XPT"))
  withr::local_dir(dir)
  expect_equal(nhanes_table("2007-2008", "E", "BMX", "BMXBMI")$cycle,
               "2007-2008")
  expect_error(nhanes_table("2007-2008", "E", "BMX", c("BMXBMI", "BMXWT")))
})
