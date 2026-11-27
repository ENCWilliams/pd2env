suppressPackageStartupMessages({
  library(tidyverse)
  library(data.table)
})
source("helpers_raw_data.R")
source("helpers_precleaning.R")

read_qc_chunk <- function(label) {
  lines <- readLines("01c_qaqc_precleaning.Rmd", warn = FALSE)
  start <- which(startsWith(lines, paste0("```{r ", label))) + 1L
  end <- which(seq_along(lines) > start & lines == "```")[1L] - 1L
  parse(text = lines[start:end])
}

check_integer_fields <- function() {
  valid <- c("0", "-100", "100.0", "1e2", "2147483647")
  stopifnot(identical(parse_strict_integer(valid), c(0L, -100L, 100L, 100L, 2147483647L)),
    all(is.na(parse_strict_integer(c("0.5", "-31.5", "100.5", "34.5",
                                    "not-numeric", "", NA, "Inf", "NaN", "2147483648")))))

  checks <- list(
    check_timezone_col(data.frame(v3 = "-31.5"), 7L, -32L),
    check_errflag_col(data.frame(v9 = "34.5"), 7L)
  )
  stopifnot(all(vapply(checks, nrow, integer(1)) == 1L),
            all(vapply(checks, function(x) x$row == 7L && x$problem == "not an integer",
                       logical(1))))
  stopifnot(identical(check_timezone_col(data.frame(v3 = c("-48", "23", "56")), 1:3, 23L)$problem,
                      rep("differs from site code 23", 2)),
            nrow(check_timezone_col(data.frame(v3 = c("-49", "57")), 1:2, 23L)) == 2L)
  flags <- check_errflag_col(data.frame(v9 = c("0", "1", "34", "151", "999")), 1:5)
  stopifnot(nrow(flags) == 1L, flags$row == 5L, flags$value == "999",
            grepl("note only", flags$problem, fixed = TRUE))
}

check_manifest_roster <- function() {
  work <- tempfile("structural-qc-")
  dir.create(work)
  on.exit(unlink(work, recursive = TRUE), add = TRUE)
  path <- file.path(work, "series_demo_full_series.csv")
  rows <- c(
    "0;2030.01.01 00:00;-32;20,5;-200;-200;-100;206;0",
    "1;2030.01.01 00:15;-32;21;-200;-200;101.5;206;34"
  )
  writeLines(rows, path)
  write_csv(tibble(series_id = "demo", site_id = "synthetic", tree_id = "tree_A",
                   organ = "trunk", file = basename(path), errflag_keep = "0;34"),
            file.path(work, "series_manifest.csv"))
  writeLines("unlisted malformed measurements", file.path(work, "series_stale_full_series.csv"))

  env <- new.env(parent = globalenv())
  env$full_series_dir <- work
  env$out_dir <- work
  env$errflag_keep <- c(0, 34)
  env$logger_tz_code <- -32L
  eval(read_qc_chunk("discover-files"), envir = env)
  stopifnot(identical(env$files, path))
  before <- tools::md5sum(path)
  eval(read_qc_chunk("read-series-metadata"), envir = env)
  stopifnot(identical(env$report$file, basename(path)), env$report$rows_checked == 2L,
            nrow(env$report$issues[[1]]) == 0L, identical(before, tools::md5sum(path)))
}

check_integer_fields()
check_manifest_roster()
cat("Manifest-scoped metadata and strict integer checks passed.\n")
