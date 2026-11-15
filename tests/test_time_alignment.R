source("helpers_time_alignment.R")

expect_error <- function(expr, message) {
  result <- tryCatch(force(expr), error = identity)
  stopifnot(inherits(result, "error"),
            grepl(message, conditionMessage(result), fixed = TRUE))
}

stopifnot(
  fixed_timezone_offset_minutes("Etc/GMT+8") == -480L,
  fixed_timezone_offset_minutes("Etc/GMT-2") == 120L,
  fixed_timezone_offset_minutes("UTC") == 0L
)
expect_error(fixed_timezone_offset_minutes("America/New_York"), "fixed zone")
expect_error(validate_time_alignment(15, "start"), "reso")
expect_error(validate_time_alignment(30, "middle"), "fluxnet_interval_anchor")
validate_time_alignment(30, "start")
validate_time_alignment(60, "end")

instants <- as.POSIXct(c("2025-06-02 07:30:00", "2025-06-02 08:00:00"), tz = "UTC")
stopifnot(identical(format_project_iso8601(instants, "Etc/GMT+8"),
                    c("2025-06-01T23:30:00-08:00", "2025-06-02T00:00:00-08:00")))
validate_stage_cadence(data.frame(ts = instants, series = "1001t"), 30)
expect_error(validate_stage_cadence(data.frame(ts = instants, series = "1001t"), 60),
             "Saved stage cadence")
hourly <- data.frame(ts = instants[1] + c(0, 3600), series = "1001t")
expect_error(validate_stage_cadence(hourly, 30), "Saved stage cadence")

if (requireNamespace("data.table", quietly = TRUE) &&
    requireNamespace("stringr", quietly = TRUE)) {
  library(data.table)
  library(stringr)
  source("helpers_raw_data.R")
  check_logger_label <- function() {
    path <- tempfile(fileext = ".csv")
    on.exit(unlink(path), add = TRUE)
    writeLines(c(
      "0;2025.06.01 00:00;4;20;-200;-200;100;0;0;",
      "1;2025.06.01 00:15;0;20;-200;-200;101;0;0;",
      "2;2025.06.01 00:30;0;20;-200;-200;102;0;0;"
    ), path)
    stopifnot(isTRUE(run_tz_qc(path, expected_code = 0)$pass),
              !isTRUE(run_tz_qc(path, expected_code = -32)$pass))

    # QC uses logger order and raw labels even when timestamps cannot be parsed.
    rows <- c(
      "1;2025.06.01 00:15;0;20;-200;-200;101;0;0;",
      "2;2025.06.01 00:30;0;20;-200;-200;102;0;0;",
      "3;invalid;4;20;-200;-200;103;0;1;",
      "4;2025.06.01 01:00;0;20;-200;-200;104;0;0;",
      "0;invalid;4;20;-200;-200;100;0;0;"
    )
    writeLines(rows, path)
    before <- tools::md5sum(path)
    report <- run_tz_qc(path, expected_code = 0)
    stopifnot(report$pass, report$n_rows == 5L,
              report$n_other_leading == 1L, report$n_other_errflag == 1L,
              report$n_other_unexpl == 0L, identical(before, tools::md5sum(path)))

    rows[3] <- sub(";1;$", ";0;", rows[3])
    writeLines(rows, path)
    report <- run_tz_qc(path, expected_code = 0)
    stopifnot(!report$pass, report$n_other_unexpl == 1L)
    warning_text <- NULL
    result <- withCallingHandlers(assert_tz_qc(report), warning = function(w) {
      warning_text <<- conditionMessage(w)
      invokeRestart("muffleWarning")
    })
    stopifnot(identical(result, report),
              grepl("Timezone QC flagged 1 file(s)", warning_text, fixed = TRUE))
    expect_error(assert_tz_qc(report, halt = TRUE), "Timezone QC flagged")

    writeLines("0;invalid", path)
    malformed <- run_tz_qc(path, expected_code = 0)
    stopifnot(!malformed$pass, malformed$note == "empty / <9 columns")
  }
  check_logger_label()
  cat("Configured logger timezone-label checks passed.\n")
} else {
  cat("Logger QC check not run: package library is unavailable.\n")
}

if (requireNamespace("treenetproc", quietly = TRUE)) {
  raw_times <- seq(as.POSIXct("2025-06-01 00:00:00", tz = "UTC"),
                   by = "15 min", length.out = 193)
  raw <- data.frame(ts = format(raw_times, "%Y-%m-%d %H:%M:%S"),
                    demo = 100 + floor(seq_along(raw_times) / 4) / 10)
  for (reso in c(30, 60)) {
    aligned <- treenetproc::proc_L1(raw, reso = reso, input = "wide",
                                   date_format = "%Y-%m-%d %H:%M:%S", tz = "UTC")
    validate_stage_cadence(aligned, reso)
    stopifnot(all(as.integer(format(aligned$ts, "%M", tz = "UTC")) %% reso == 0))
  }
  cat("Synthetic treenetproc L1 cadence checks passed.\n")
} else {
  cat("Synthetic treenetproc check not run: package library is unavailable.\n")
}
cat("R time-alignment checks passed.\n")
