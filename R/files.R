# Output writers. Each creates the parent directory and returns the path,
# which lets file targets track what they wrote.

writable <- function(path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  path
}

figure_file <- function(plot, path, width, height) {
  ggplot2::ggsave(writable(path), plot, width = width, height = height,
                  dpi = 150, bg = "white")
  path
}

table_file <- function(tbl, path) {
  readr::write_csv(tbl, writable(path))
  path
}

lines_file <- function(lines, path) {
  writeLines(lines, writable(path))
  path
}
