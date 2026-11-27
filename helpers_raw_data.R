# Parse TOMST downloads and check point dendrometer timezone labels for 01a_–01c_.


# Nine fields with an optional trailing semicolon.
raw_value_cols <- c("t1", "t2", "t3", "value", "ch8", "errflag")
raw_cols <- c("idx", "ts", "tz", raw_value_cols)
tomst_ncol <- length(raw_cols)

# Structural expectations and recognized flags for the TOMST format.
tomst_constant_fields <- c(t2 = -200, t3 = -200, ch8 = 206)
tomst_recognized_errflags <- c(0, 1, 34, 151)
tomst_tz_label_range <- c(-48L, 56L)


# Ignore idx when comparing candidates because it resets in each file.
canonical_reconciliation_record <- function(rec) {
  if (is.null(rec) || nrow(rec) == 0L) return(NULL)
  compare_cols <- setdiff(raw_cols, c("idx", "ts"))
  out <- as.data.frame(
    rec[order(rec$ts), c("ts", compare_cols), drop = FALSE]
  )
  rownames(out) <- NULL
  out
}


classify_same_date_tie <- function(candidate_records, best_indices) {
  if (length(best_indices) < 2L) return("none")

  records <- lapply(
    candidate_records[best_indices], canonical_reconciliation_record
  )
  if (any(vapply(records, is.null, logical(1)))) {
    return("unresolved_same_date_tie")
  }

  reference <- records[[1L]]
  if (all(vapply(records[-1L], identical, logical(1), y = reference))) {
    "tie_identical"
  } else {
    "unresolved_same_date_tie"
  }
}


require_resolved_same_date_tie <- function(tie_status, details = NULL) {
  if (identical(tie_status, "unresolved_same_date_tie")) {
    message <- "Materially different same-date candidates share the best score."
    if (!is.null(details) && nzchar(details)) {
      message <- paste(message, details)
    }
    stop(message, call. = FALSE)
  }
  invisible(tie_status)
}


# Raw file discovery

# Discover data_ files only. The identity check reads command_ companions.
raw_file_prefix <- "data_"

raw_file_pattern <- function(serial = NULL) {
  if (is.null(serial)) {
    paste0("^", raw_file_prefix, ".*\\.csv$")
  } else {
    paste0("^", raw_file_prefix, serial, "_")
  }
}

raw_filename_pattern <- raw_file_pattern()


# Ignore padding without changing the text or order of content rows.
read_nonblank_raw_lines <- function(path) {
  rows <- readLines(path, warn = FALSE)
  rows[nzchar(trimws(rows))]
}


inspect_raw_file_content <- function(path) {
  rows <- read_nonblank_raw_lines(path)
  empty <- length(rows) == 0L ||
    all(grepl("File is empty", rows, ignore.case = TRUE))
  if (empty) {
    return(list(empty = TRUE, n_nonblank_rows = length(rows), content_md5 = NA_character_))
  }

  # Normalize line endings and padding for comparison; sources stay intact.
  scratch <- tempfile("raw-content-")
  on.exit(unlink(scratch), add = TRUE)
  writeLines(rows, scratch, useBytes = TRUE)
  list(empty = FALSE, n_nonblank_rows = length(rows),
       content_md5 = unname(tools::md5sum(scratch)))
}


# Keep the latest identical download so its date cutoff preserves coverage.
mark_identical_raw_files <- function(file_info) {
  file_info <- file_info[order(-as.numeric(file_info$download_date), file_info$file), ]
  file_info$duplicate_of <- rep(NA_character_, nrow(file_info))
  retained <- integer()
  for (i in seq_len(nrow(file_info))) {
    matches <- retained[
      file_info$serial[retained] == file_info$serial[i] &
        file_info$content_md5[retained] == file_info$content_md5[i]
    ]
    duplicate <- NA_integer_
    if (length(matches)) {
      rows <- read_nonblank_raw_lines(file_info$path[i])
      for (j in matches) {
        if (identical(rows, read_nonblank_raw_lines(file_info$path[j]))) {
          duplicate <- j
          break
        }
      }
    }
    if (is.na(duplicate)) {
      retained <- c(retained, i)
    } else {
      file_info$duplicate_of[i] <- file_info$file[duplicate]
    }
  }
  file_info
}


# Use downloaded-data headers for identity and skip connection records.
check_raw_file_identity <- function(path, serial = get_serial(path)) {
  command_name <- sub("^data_", "command_", basename(path), ignore.case = TRUE)
  companions <- list.files(dirname(path), full.names = TRUE)
  companions <- companions[tolower(basename(companions)) == tolower(command_name)]
  result <- data.frame(
    file = basename(path), serial = serial, command_file = command_name,
    n_downloaded_headers = 0L, header_serials = "", header_rows = "",
    status = "missing_companion", stringsAsFactors = FALSE
  )
  if (!length(companions)) return(result)
  if (length(companions) > 1L) {
    result$status <- "ambiguous_companion"
    return(result)
  }

  rows <- readLines(companions, warn = FALSE)
  matches <- regmatches(rows, gregexpr(
    "@E=\\$[0-9a-f]+;&;&[^#\\r\\n]*#[0-9]{8}(?![0-9])",
    rows, ignore.case = TRUE, perl = TRUE
  ))
  headers <- unlist(matches, use.names = FALSE)
  serials <- unique(sub(".*#", "", headers))
  n_headers <- sum(stringr::str_count(rows, stringr::regex("@E=", ignore_case = TRUE)))
  result$n_downloaded_headers <- n_headers
  result$header_serials <- paste(serials, collapse = ";")
  result$header_rows <- paste(rep(seq_along(rows), lengths(matches)), collapse = ";")
  result$status <- if (n_headers == 0L) {
    "missing_downloaded_header"
  } else if (length(headers) != n_headers) {
    "unparseable_downloaded_header"
  } else if (length(serials) > 1L) {
    "mixed_downloaded_serials"
  } else if (!identical(serials, serial)) {
    "serial_mismatch"
  } else {
    "match"
  }
  result
}


# Select the decimal separator for the whole column.
parse_flex_numeric <- function(x) {
  looks_comma_decimal <- any(grepl("^-?\\d+,\\d+$", x), na.rm = TRUE)
  if (looks_comma_decimal) x <- gsub(",", ".", x, fixed = TRUE)
  suppressWarnings(as.numeric(x))
}

# Structural QC must reject fractions before conversion can truncate them.
parse_strict_integer <- function(x) {
  value <- suppressWarnings(as.numeric(x))
  valid <- is.finite(value) & value == trunc(value) &
    abs(value) <= .Machine$integer.max
  value[!valid] <- NA_real_
  as.integer(value)
}


# Field checks for the reconciled TOMST series reviewed in 01c_.
make_issues <- function(rows, field, values, problem, review = "structural") {
  tibble(row = rows, field = field, value = as.character(values), problem = problem, review = review)
}

check_timezone_col <- function(df, orig_row, expected_code) {
  v3 <- parse_strict_integer(df$v3)
  reason <- case_when(
    is.na(v3) ~ "not an integer",
    !between(v3, tomst_tz_label_range[1], tomst_tz_label_range[2]) ~ "outside the TOMST time-zone range",
    v3 != expected_code ~ paste("differs from site code", expected_code)
  )
  bad <- which(!is.na(reason))
  make_issues(orig_row[bad], "col3", df$v3[bad], reason[bad], review = "informational")
}

check_temp_col <- function(df, orig_row) {
  v4 <- parse_flex_numeric(df$v4)
  bad_na <- which(is.na(v4))
  make_issues(orig_row[bad_na], "col4_temp_C", df$v4[bad_na],
              "could not parse as a number")
}

check_constant_col <- function(df, orig_row, col, field_label, expected) {
  v <- suppressWarnings(as.numeric(df[[col]]))
  bad <- which(is.na(v) | v != expected)
  make_issues(orig_row[bad], field_label, df[[col]][bad],
              paste0("expected ", expected), review = "informational")
}

check_measurement_col <- function(df, orig_row) {
  v7 <- parse_strict_integer(df$v7)
  bad_na <- which(is.na(v7))
  make_issues(orig_row[bad_na], "col7", df$v7[bad_na], "not an integer")
}

check_errflag_col <- function(df, orig_row) {
  v9 <- parse_strict_integer(df$v9)
  bad_na <- which(is.na(v9))
  issues_na <- make_issues(orig_row[bad_na], "col9", df$v9[bad_na],
                            "not an integer", review = "informational")

  unexpected <- which(!is.na(v9) & !(v9 %in% tomst_recognized_errflags))
  issues_unexpected <- make_issues(orig_row[unexpected], "col9", df$v9[unexpected],
                                    paste0("value not in known set {",
                                           paste(tomst_recognized_errflags, collapse = ","),
                                           "} - note only, verify if new/valid"), review = "informational")

  bind_rows(issues_na, issues_unexpected)
}

# Count fields before parsing so a misplaced delimiter cannot shift the measurements.
check_csv_file <- function(path, expected_code) {
  raw <- readLines(path, warn = FALSE)
  raw <- raw[nzchar(raw)]  # drop blank lines

  if (length(raw) == 0) {
    return(list(n_rows = 0, n_cols_mode = NA, ok = FALSE,
                issues = make_issues(NA_integer_, "file", "", "file is empty")))
  }

  ncols <- stringr::str_count(raw, ";") + 1L
  ncol_mode <- as.integer(names(sort(table(ncols), decreasing = TRUE))[1])

  bad_ncol_rows <- which(ncols != tomst_ncol)
  ncol_issues <- make_issues(bad_ncol_rows, "ncol", ncols[bad_ncol_rows],
                              paste0("expected ", tomst_ncol, " fields, found ",
                                     ncols[bad_ncol_rows]))

  # Column checks use the well-formed rows.
  good_rows <- which(ncols == tomst_ncol)
  if (length(good_rows) == 0) {
    return(list(n_rows = length(raw), n_cols_mode = ncol_mode, ok = FALSE,
                issues = ncol_issues))
  }

  df <- read.table(text = raw[good_rows], sep = ";", header = FALSE,
                    colClasses = "character", quote = "", comment.char = "",
                    strip.white = FALSE)
  names(df) <- paste0("v", seq_len(tomst_ncol))
  orig_row <- good_rows  # map back to original line numbers

  issues <- bind_rows(
    ncol_issues,
    check_timezone_col(df, orig_row, expected_code),
    check_temp_col(df, orig_row),
    check_constant_col(df, orig_row, "v5", "col5", tomst_constant_fields[["t2"]]),
    check_constant_col(df, orig_row, "v6", "col6", tomst_constant_fields[["t3"]]),
    check_measurement_col(df, orig_row),
    check_constant_col(df, orig_row, "v8", "col8", tomst_constant_fields[["ch8"]]),
    check_errflag_col(df, orig_row)
  )

  list(n_rows = length(raw), n_cols_mode = ncol_mode,
       ok = !any(issues$review == "structural"), issues = issues)
}

# Collect file-level structural status together with all row-level findings.
batch_check_csv <- function(files, expected_code) {
  if (length(files) == 0) {
    warning("No series files supplied for structural QC.")
    return(invisible(NULL))
  }

  results <- map(files, function(f) {
    tryCatch(check_csv_file(f, expected_code), error = function(e) {
      list(n_rows = NA, n_cols_mode = NA, ok = FALSE,
           issues = make_issues(NA_integer_, "file", "", conditionMessage(e)))
    })
  })

  rows <- map2(files, results, function(f, res) {
    tibble(
      file        = basename(f),
      n_rows      = res$n_rows,
      n_cols_mode = res$n_cols_mode,
      ok          = res$ok,
      n_issues    = sum(res$issues$review == "structural")
    )
  })

  summary_df <- list_rbind(rows)
  summary_df$issues <- map(results, "issues")
  summary_df
}

# Inspect the original row, value and reason for each finding in one file.
print_issues <- function(report, file_name) {
  i <- match(file_name, report$file)
  if (is.na(i)) stop("file not found in report: ", file_name)
  if (nrow(report$issues[[i]]) == 0) {
    cat(file_name, ": no issues found\n")
  } else {
    cat(file_name, ": ", nrow(report$issues[[i]]), " finding(s)\n", sep = "")
    print(report$issues[[i]])
  }
}

# Describe affected row numbers in the compact structural report.
longest_consecutive_run <- function(rows) {
  rows <- sort(unique(rows[!is.na(rows)]))
  if (length(rows) == 0) return(NA_character_)
  if (length(rows) == 1) return(as.character(rows))

  run_id <- cumsum(c(1, diff(rows) != 1))
  run_lengths <- tapply(rows, run_id, length)
  best_run <- names(run_lengths)[which.max(run_lengths)]
  run_rows <- rows[run_id == as.integer(best_run)]

  if (length(run_rows) == 1) {
    as.character(run_rows)
  } else {
    paste(min(run_rows), max(run_rows), sep = "-")
  }
}

compact_row_ranges <- function(rows, max_runs = 10) {
  rows <- sort(unique(rows[!is.na(rows)]))
  if (length(rows) == 0) return(NA_character_)

  run_id <- cumsum(c(1, diff(rows) != 1))
  runs <- split(rows, run_id)
  run_strs <- map_chr(runs, function(r) {
    if (length(r) == 1) as.character(r) else paste(min(r), max(r), sep = "-")
  })

  if (length(run_strs) > max_runs) {
    paste0(paste(run_strs[seq_len(max_runs)], collapse = ", "),
           ", ... (+", length(run_strs) - max_runs, " more)")
  } else {
    paste(run_strs, collapse = ", ")
  }
}

# Count missing fields in one series file, retaining the column names used in the report.
check_na_by_file <- function(f) {
  tryCatch({
    raw_lines <- gsub(",", ".", readLines(f, warn = FALSE))  # normalize decimal separator, same as other raw-read chunks
    df <- read.table(text = raw_lines, header = FALSE, sep = ";", dec = ".") %>%
      as_tibble(.name_repair = tolower)

    na_counts <- df %>%
      summarise(across(everything(), ~ sum(is.na(.)))) %>%
      pivot_longer(everything(), names_to = "column", values_to = "n_na") %>%
      filter(n_na > 0) %>%  # only keep columns that actually have NAs
      mutate(file = basename(f))

    na_counts  # tibble with 0 rows if no NAs anywhere
  }, error = function(e) {
    message("  Skipped (parse failure): ", basename(f), " - ", e$message)
    NULL
  })
}

# Identify jumps using physical file order. Keep logger indices independent of the clock.
download_order_events <- function(rows, interval_minutes) {
  clock <- filter(rows, !is.na(ts))
  step <- diff(as.numeric(clock$ts))
  back <- which(step < 0) + 1L
  ahead <- which(step > interval_minutes * 60) + 1L
  next_back <- back[findInterval(ahead, back) + 1L]
  returns <- which(clock$ts[next_back] < clock$ts[ahead])
  excursions <- ahead[returns]

  indexed <- transmute(rows, source_line, index = parse_strict_integer(idx)) %>% filter(!is.na(index))
  index_back <- which(diff(as.double(indexed$index)) < 0) + 1L
  tibble(
    event = rep(c("clock_backward", "clock_ahead_then_back", "index_backward"),
                c(length(back), length(excursions), length(index_back))),
    before_line = c(clock$source_line[back - 1L], clock$source_line[excursions - 1L], indexed$source_line[index_back - 1L]),
    event_line = c(clock$source_line[back], clock$source_line[excursions], indexed$source_line[index_back]),
    return_line = c(rep(NA_integer_, length(back)), clock$source_line[next_back[returns]], rep(NA_integer_, length(index_back)))
  ) %>% arrange(event_line)
}

# Show the recorded rows immediately before and after each requested source line.
download_row_context <- function(rows, lines) {
  positions <- which(rows$source_line %in% lines)
  nearby <- sort(unique(c(positions - 1L, positions, positions + 1L)))
  slice(rows, nearby[nearby >= 1L & nearby <= nrow(rows)])
}

# Represent each distinct eligible reading at a repeated timestamp by one recorded row and its copy count.
duplicate_reading_versions <- function(df, preferred_tz = NULL, match_tz = FALSE) {
  repeated <- duplicated(df$ts) | duplicated(df$ts, fromLast = TRUE)
  fields <- c("ts", if (match_tz) "tz", raw_value_cols)
  df[repeated, ] %>%
    mutate(file_row = which(repeated)) %>%
    filter(errflag %in% 0L | !any(errflag %in% 0L), .by = ts) %>%
    summarise(
      copies = n(),
      first_row = first(file_row),
      keep_row = file_row[which.max(tz %in% preferred_tz)],
      .by = all_of(fields)
    )
}

# Preserve the reader's existing file-order fallback for previously saved series with repeated timestamps.
collapse_duplicate_timestamps <- function(df, preferred_tz = NULL) {
  df <- as_tibble(df)
  if (!anyDuplicated(df$ts)) return(arrange(df, ts))
  winners <- duplicate_reading_versions(df, preferred_tz) %>% arrange(desc(copies), first_row) %>% distinct(ts, .keep_all = TRUE)
  slice(df, c(which(!df$ts %in% winners$ts), winners$keep_row)) %>% arrange(ts)
}


# Parse year-first and day-first times with optional seconds.
# Keep repeated timestamps for QC plots when collapse = FALSE.
# 01b_ keeps seconds and source lines so its sampling-grid check can log each excluded row.
read_raw_file <- function(path, collapse = TRUE, log_exclusions = NULL, keep_source = FALSE, keep_nonzero_seconds = FALSE) {
  raw <- readLines(path, warn = FALSE)
  source_line <- seq_along(raw)

  # Accept raw rows and merged rows without a trailing semicolon.
  well_formed <- nzchar(raw) & str_count(raw, ";") %in% c(tomst_ncol - 1L, tomst_ncol)
  source_line <- source_line[well_formed]
  raw <- raw[well_formed]
  if (length(raw) == 0) return(NULL)

  index_type <- if (keep_source) col_character() else col_guess()
  df <- read_delim(I(raw), delim = ";", col_names = FALSE,
                   col_types = cols(X1 = index_type, X2 = col_character()), show_col_types = FALSE, lazy = FALSE)
  if (ncol(df) == tomst_ncol + 1L) df <- df[, -ncol(df)]   # drop trailing empty column
  names(df) <- raw_cols
  raw_timestamp <- df$ts

  # Treat date-only records as midnight.
  date_only <- !grepl(":", df$ts)
  df$ts[date_only] <- paste(df$ts[date_only], "00:00:00")
  
  df <- df %>%
    mutate(across(c(t1, t2, t3, value), parse_flex_numeric)) %>%
    mutate(ts = parse_date_time(ts, orders = c("ymd HMS", "ymd HM", "dmy HMS", "dmy HM"), tz = "UTC", quiet = TRUE))

  n_bad_ts <- sum(is.na(df$ts))
  if (n_bad_ts > 0) {
    cat("  WARNING:", basename(path), "-", n_bad_ts,
        "row(s) dropped: timestamp did not match any known format\n")
  }

  rejected <- is.na(df$ts)
  if (!keep_nonzero_seconds) {
    nonzero_seconds <- !rejected & lubridate::second(df$ts) != 0
    if (is.null(log_exclusions) && any(nonzero_seconds)) {
      cat("  QC:", basename(path), "-", sum(nonzero_seconds), "row(s) dropped: nonzero seconds\n")
    }
    rejected <- rejected | nonzero_seconds
  }
  if (!is.null(log_exclusions)) {
    log_exclusions(df[rejected, ] %>%
      mutate(source_file = basename(path),
             source_path = normalizePath(path, winslash = "/", mustWork = TRUE),
             source_line = source_line[rejected],
             raw_timestamp = raw_timestamp[rejected],
             reason = if_else(is.na(ts), "unparseable_timestamp", "nonzero_seconds")) %>%
      select(source_file, source_path, source_line, reason, raw_timestamp, everything()))
  }
  if (keep_source) df <- mutate(df, source_line = source_line, raw_timestamp = raw_timestamp)
  df <- df[!rejected, ]

  if (collapse) collapse_duplicate_timestamps(df) else df
}


# Filename parsing

get_serial <- function(fname) {
  str_extract(basename(fname), "\\d{8}")
}

# Accept download dates with or without a part suffix.
get_download_date <- function(fname) {
  m <- str_match(basename(fname), "_(\\d{4})_(\\d{2})_(\\d{2})(?:_|\\.)")
  if (is.na(m[1, 1])) return(as.Date(NA))
  as.Date(paste(m[1, 2], m[1, 3], m[1, 4], sep = "-"))
}


# Point dendrometer timezone labels are quarter-hour offsets.
# Allow other labels on leading startup rows or errflag == 1.
# Check labels before timestamp filtering.

tz_check_file <- function(file, expected_code) {
  this_serial <- str_extract(basename(file), "\\d{8}")

  dt <- tryCatch(fread(file, sep = ";", dec = ",", header = FALSE, fill = TRUE),
                 error = function(e) NULL)

  # Empty or malformed files must produce a report row rather than fail setnames().
  if (is.null(dt) || nrow(dt) == 0 || ncol(dt) < tomst_ncol) {
    return(data.table(
      file = basename(file), serial = this_serial,
      n_rows = if (is.null(dt)) 0L else nrow(dt),
      expected_code = expected_code,
      expected_present = FALSE, expected_predominant = FALSE,
      n_other_unexpl = NA_integer_, note = paste0("empty / <", tomst_ncol, " columns")))
  }

  setnames(dt, seq_along(raw_cols), raw_cols)
  setorder(dt, idx)        # Use the point dendrometer's index order to identify the initial block.

  n          <- nrow(dt)
  has_expected <- any(dt$tz == expected_code, na.rm = TRUE)
  first_expected <- if (has_expected) which(dt$tz == expected_code)[1] else NA_integer_
  is_leading <- if (has_expected) seq_len(n) < first_expected else rep(TRUE, n)

  other    <- dt$tz != expected_code
  errflag1 <- dt$errflag %in% 1            # treats NA as "not 1"
  unexplained <- other & !is_leading & !errflag1

  data.table(
    file              = basename(file),
    serial            = this_serial,
    n_rows            = n,
    expected_code     = expected_code,
    pct_expected      = round(100 * mean(dt$tz == expected_code, na.rm = TRUE), 2),
    expected_present  = has_expected,
    expected_predominant = isTRUE(has_expected && mean(dt$tz == expected_code, na.rm = TRUE) > 0.5),
    other_values      = paste(sort(unique(dt$tz[other])), collapse = ","),
    n_other           = sum(other, na.rm = TRUE),
    n_other_leading   = sum(other & is_leading, na.rm = TRUE),
    n_other_errflag   = sum(other & errflag1,  na.rm = TRUE),
    n_other_unexpl    = sum(unexplained, na.rm = TRUE),
    n_errflag1        = sum(errflag1, na.rm = TRUE),
    note              = NA_character_
  )
}

run_tz_qc <- function(files, expected_code) {
  report <- rbindlist(lapply(files, tz_check_file, expected_code = expected_code), fill = TRUE)
  report[, pass := expected_present & expected_predominant & n_other_unexpl == 0]
  report[]
}

# Use this helper to request a warning or stop during an explicit QC review.
assert_tz_qc <- function(report, halt = FALSE, ignore = character()) {
  bad <- report[!(pass %in% TRUE) & !(serial %in% ignore)]
  if (nrow(bad) == 0) {
    message("Timezone QC: all files passed",
            if (length(ignore)) paste0(" (ignoring: ", paste(ignore, collapse = ", "), ")") else "",
            ".")
  } else {
    msg <- paste0("Timezone QC flagged ", nrow(bad), " file(s): ",
                  paste(bad$file, collapse = ", "))
    if (halt) stop(msg, call. = FALSE) else warning(msg, call. = FALSE)
  }
  invisible(report)
}
