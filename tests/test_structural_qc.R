suppressPackageStartupMessages({
  library(tidyverse)
  library(data.table)
})
source("helpers_raw_data.R")

read_qc_chunk <- function(label) {
  lines <- readLines("01c_qaqc_precleaning.Rmd", warn = FALSE)
  start <- which(startsWith(lines, paste0("```{r ", label))) + 1L
  end <- which(seq_along(lines) > start & lines == "```")[1L] - 1L
  parse(text = lines[start:end])
}

for (label in c(
  "preview-csv-files-fn", "make-issues-fn", "check-index-col-fn",
  "check-datetime-col-fn", "check-timezone-col-fn", "check-temp-col-fn",
  "check-constant-col-fn", "check-measurement-col-fn", "check-errflag-col-fn",
  "check-csv-file-fn", "batch-check-csv-fn", "longest-consecutive-run-fn",
  "compact-row-ranges-fn"
)) eval(read_qc_chunk(label))

check_integer_fields <- function() {
  valid <- c("0", "-100", "100.0", "1e2", "2147483647")
  stopifnot(identical(parse_strict_integer(valid), c(0L, -100L, 100L, 100L, 2147483647L)),
    all(is.na(parse_strict_integer(c("0.5", "-31.5", "100.5", "34.5",
                                    "not-numeric", "", NA, "Inf", "NaN", "2147483648")))))

  checks <- list(
    check_index_col(data.frame(v1 = "0.5"), 7L),
    check_timezone_col(data.frame(v3 = "-31.5"), 7L),
    check_measurement_col(data.frame(v7 = "100.5"), 7L),
    check_errflag_col(data.frame(v9 = "34.5"), 7L)
  )
  stopifnot(all(vapply(checks, nrow, integer(1)) == 1L),
            all(vapply(checks, function(x) x$row == 7L && x$problem == "not an integer",
                       logical(1))))
  stopifnot(nrow(check_index_col(data.frame(v1 = c("0", "1")), 1:2)) == 0L,
            nrow(check_measurement_col(data.frame(v7 = c("-100", "0", "100")), 1:3)) == 0L,
            nrow(check_timezone_col(data.frame(v3 = c("-48", "23", "56")), 1:3)) == 0L,
            nrow(check_timezone_col(data.frame(v3 = c("-49", "57")), 1:2)) == 2L)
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
    "1;2030.01.01 00:15;-32;21;-200;-200;101;206;34"
  )
  writeLines(rows, path)
  write_csv(tibble(series_id = "demo", site_id = "synthetic", tree_id = "tree_A",
                   organ = "trunk", file = basename(path)),
            file.path(work, "series_manifest.csv"))
  writeLines("unlisted malformed measurements", file.path(work, "series_stale_full_series.csv"))

  env <- new.env(parent = globalenv())
  env$full_series_dir <- work
  env$out_dir <- work
  eval(read_qc_chunk("discover-files"), envir = env)
  stopifnot(identical(env$files, path))
  preview <- capture.output(eval(read_qc_chunk("preview-raw-format"), envir = env))
  stopifnot(any(grepl(basename(path), preview, fixed = TRUE)),
            !any(grepl("series_manifest.csv|series_stale", preview)))
  env$report_path <- function(filename) file.path(work, filename)

  before <- tools::md5sum(path)
  eval(read_qc_chunk("data-format-check-report"), envir = env)
  stopifnot(env$report$ok, env$report$n_issues == 0L,
            identical(names(env$report), c("file", "n_rows", "n_cols_mode", "ok", "n_issues", "issues")),
            nrow(env$issues_summary) == 0L, identical(before, tools::md5sum(path)),
            !file.exists(file.path(work, "structural_issues_summary.csv")))

  rows[2] <- sub(";101;", ";101.5;", rows[2], fixed = TRUE)
  writeLines(rows, path)
  eval(read_qc_chunk("data-format-check-report"), envir = env)
  stopifnot(!env$report$ok, env$report$n_issues == 1L,
            env$report$issues[[1]]$field == "col7")
  summary <- read_csv(file.path(work, "structural_issues_summary.csv"), show_col_types = FALSE)
  stopifnot(identical(names(summary), c("file", "field", "n_issues", "example_problem",
                                       "n_rows_affected", "longest_run", "row_ranges")),
            summary$file == basename(path), summary$field == "col7",
            summary$n_issues == 1L, summary$n_rows_affected == 1L)

  writeLines("no delimiters", path)
  malformed <- check_csv_file(path)
  stopifnot(!malformed$ok, malformed$n_cols_mode == 1L,
            malformed$issues$problem == "expected 9 fields, found 1")
}

check_integer_fields()
check_manifest_roster()
cat("Manifest-scoped structural QC and strict integer checks passed.\n")
