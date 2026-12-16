test_that("writable creates nested directories and returns the path", {
  path <- file.path(withr::local_tempdir(), "a", "b", "c.txt")
  expect_equal(writable(path), path)
  expect_true(dir.exists(dirname(path)))
})

test_that("table_file, lines_file, and figure_file write what they return", {
  dir <- withr::local_tempdir()
  tbl <- tibble::tibble(x = 1:2, y = c("a", "b"))
  csv <- table_file(tbl, file.path(dir, "t", "x.csv"))
  expect_equal(as.data.frame(readr::read_csv(csv, show_col_types = FALSE)),
               as.data.frame(tbl), ignore_attr = TRUE)
  txt <- lines_file(c("one", "two"), file.path(dir, "l", "x.txt"))
  expect_equal(readLines(txt), c("one", "two"))
  png <- figure_file(ggplot2::ggplot(tbl, ggplot2::aes(x, x)) +
                       ggplot2::geom_point(),
                     file.path(dir, "f", "x.png"), width = 2, height = 2)
  expect_gt(file.size(png), 0)
})
