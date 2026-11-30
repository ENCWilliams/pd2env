# Build the shared package-independent checkpoint.

package_input_format_version <- "7"

# Lowercase workflow keys map to the installed package names.
package_names <- c(treenetproc = "treenetproc", dendroanalyst = "dendRoAnalyst",
                   dendrometer = "dendrometeR")

package_input_selection <- function(series_ids, period, tz) {
  if (!is.null(series_ids)) {
    if (!is.character(series_ids) || !length(series_ids) ||
        anyNA(series_ids) || any(!nzchar(series_ids))) {
      stop("process_series must be NULL or nonempty series IDs.")
    }
    series_ids <- sort(unique(series_ids))
  }
  bounds <- NULL
  if (!is.null(period)) {
    if (length(period) != 2L) stop("process_period must be NULL or two timestamps.")
    bounds <- as.POSIXct(period, tz = tz)
    if (anyNA(bounds) || bounds[1] >= bounds[2]) {
      stop("process_period needs increasing start/end timestamps.")
    }
  }
  list(
    series_ids = series_ids, bounds = bounds,
    settings = tibble::tibble(
      process_series = if (is.null(series_ids)) NA_character_ else paste(series_ids, collapse = ";"),
      process_start = if (is.null(bounds)) NA_character_ else format(bounds[1], tz = tz, format = "%Y-%m-%d %H:%M:%S"),
      process_end = if (is.null(bounds)) NA_character_ else format(bounds[2], tz = tz, format = "%Y-%m-%d %H:%M:%S")
    )
  )
}

precleaned_checkpoint_checksums <- function(directory) {
  files <- c("precleaned_data.rds", "precleaning_settings.csv",
             "precleaning_status.csv", "series_manifest.csv", "deployment_manifest.csv")
  paths <- file.path(directory, files)
  if (any(!file.exists(paths))) {
    stop("Incomplete precleaned checkpoint; re-run 01c_. Missing: ",
         paste(files[!file.exists(paths)], collapse = ", "), call. = FALSE)
  }
  stats::setNames(unname(tools::md5sum(paths)), files)
}

read_package_input_settings <- function(packages, checkpoint_md5 = precleaned_checkpoint_checksums(precleaned_dir)) {
  settings <- readr::read_csv(file.path(package_input_dir, "input_settings.csv"),
    col_types = readr::cols(.default = readr::col_character()))
  current <- dplyr::bind_cols(
    precleaning_settings(site_id, project_tz, errflag_keep),
    package_input_selection(process_series, process_period, project_tz)$settings
  )
  selected <- strsplit(settings$selected_outputs, ";", fixed = TRUE)[[1]]
  if (!all(packages %in% selected) ||
      settings$package_input_format_version != package_input_format_version ||
      !purrr::every(names(current), function(field) identical(settings[[field]], current[[field]]))) {
    stop("Package inputs are stale or unselected. After changing error flags, rerun from 01b_. After other QC or package selection changes, rerun from 01c_ or 02b_ respectively.")
  }
  checksums <- readr::read_csv(file.path(package_input_dir, "checkpoint_checksums.csv"),
    col_types = readr::cols(.default = readr::col_character()))
  if (!identical(stats::setNames(checksums$md5, checksums$file),
                 checkpoint_md5)) {
    stop("The checkpoint changed; rerun 02b_ before processing.")
  }
  if ("dendrometeR" %in% packages &&
      settings$dendrometer_interval_minutes != as.character(expected_raw_sampling_interval_minutes)) {
    stop("Raw cadence changed; rerun 02b_ for dendrometeR.")
  }
  settings
}

treenetproc_input_series <- function() {
  coverage <- readr::read_csv(file.path(package_input_dir, "export_coverage.csv"),
    col_types = readr::cols(series_id = readr::col_character()))
  ids <- coverage |>
    dplyr::filter(selected_for_export, dendrometer_observations > 0 | temperature_observations > 0) |>
    dplyr::pull(series_id)
  if (!length(ids)) stop("No selected treenetproc inputs; review 02b_ export coverage.")
  ids
}

treenetproc_stage_files <- function(directory, suffix) {
  read_package_input_settings("treenetproc")
  paths <- file.path(directory, paste0(treenetproc_input_series(), suffix))
  if (any(!file.exists(paths))) {
    stop("Missing selected stage files; rerun the preceding treenetproc stage: ",
         paste(basename(paths[!file.exists(paths)]), collapse = ", "))
  }
  paths
}

empty_precleaned_data <- function(tz) {
  tibble::tibble(
    series_id = character(), site_id = character(), tree_id = character(),
    organ = character(), ts = as.POSIXct(character(), tz = tz),
    value = double(), temperature = double(), errflag = double()
  )
}

# Attach the supplying point dendrometer to each reading using its series and local deployment date.
identify_reading_sensors <- function(readings, deployments, manifest, tz) {
  readings <- dplyr::mutate(readings, date = as.Date(ts, tz = tz))
  dates <- dplyr::distinct(readings, series_id, date)
  windows <- deployments %>%
    dplyr::mutate(end = dplyr::coalesce(removal_date, max(effective_start, dates$date) + 1L))
  sensor_dates <- dates %>%
    dplyr::inner_join(windows, by = dplyr::join_by(series_id, date >= effective_start, date < end),
                      unmatched = c("error", "drop")) %>%
    dplyr::distinct(series_id, date, sensor_sn)
  if (!anyDuplicated(sensor_dates[c("series_id", "date")])) {
    return(dplyr::left_join(readings, sensor_dates, by = c("series_id", "date"), relationship = "many-to-one"))
  }

  # When deployment dates overlap on one tree and organ, use the recorded serial at each timestamp.
  report <- manifest[["provenance_file"]]
  if (is.null(report)) {
    stop("Overlapping sensor deployments need the 01b_ observation provenance. Rerun 01b_ and 01c_ to link that report.")
  }
  origin <- readr::read_csv(here::here("01b_merge_reports", unique(report)),
    col_types = readr::cols_only(series_id = readr::col_character(), ts = readr::col_datetime(),
                                 serial = readr::col_character()))
  readings %>%
    dplyr::inner_join(origin, by = c("series_id", "ts"), relationship = "one-to-one",
                      unmatched = c("error", "drop")) %>%
    dplyr::rename(sensor_sn = serial)
}

# Summarize the finite sensor readings for one measurement channel.
measurement_range <- function(x) {
  observed <- x[is.finite(x)]
  if (!length(observed)) return(tibble(min = NA_real_, max = NA_real_))
  tibble(min = min(observed), max = max(observed))
}

# Group readings at or above the TOMST limit until the next observed reading below it.
summarize_tomst_limit <- function(sensor_readings) {
  sensor_readings %>%
    filter(is.finite(displacement_um)) %>%
    arrange(ts) %>%
    group_by(sensor_sn, series_id) %>%
    mutate(at_limit = displacement_um >= 8890,
           limit_period = cumsum(at_limit & !lag(at_limit, default = FALSE)),
           next_reading = lead(ts),
           record_end = last(ts),
           final_displacement_um = last(displacement_um)) %>%
    filter(at_limit) %>%
    group_by(limit_period, .add = TRUE) %>%
    summarise(first_at_limit = first(ts), last_at_limit = last(ts),
              readings_at_or_above = n(), peak_um = max(displacement_um),
              next_below = last(next_reading), record_end = last(record_end),
              final_displacement_um = last(final_displacement_um),
              .groups = "drop")
}

# Find missing instrument timestamps between each series' first and last recorded times.
summarize_timestamp_gaps <- function(readings, interval_minutes) {
  timestamps <- distinct(readings, tree_id, ts)
  spans <- timestamps %>%
    group_by(tree_id) %>%
    summarise(first_ts = min(ts), last_ts = max(ts), .groups = "drop")

  # Anchor the sampling grid to local midnight, then trim it to the recorded span.
  grid <- spans %>%
    mutate(ts = map2(first_ts, last_ts,
                     ~ seq(floor_date(.x, "day"), .y, by = paste(interval_minutes, "mins")))) %>%
    unnest(ts) %>%
    filter(ts >= first_ts) %>%
    select(tree_id, ts)
  off_grid <- anti_join(timestamps, grid, by = c("tree_id", "ts"))
  missing <- grid %>%
    anti_join(timestamps, by = c("tree_id", "ts")) %>%
    arrange(tree_id, ts) %>%
    mutate(gap_id = cumsum(coalesce(
      as.numeric(difftime(ts, lag(ts), units = "mins")) != interval_minutes, TRUE
    )), .by = tree_id)

  runs <- missing %>%
    count(tree_id, gap_id, name = "slots") %>%
    summarise(n_gaps = n(), missing_rows = sum(slots), mean_gap_rows = mean(slots),
              longest_gap_rows = max(slots, 0L), .by = tree_id)
  summary <- spans %>%
    select(tree_id) %>%
    left_join(runs, by = "tree_id") %>%
    left_join(count(off_grid, tree_id, name = "off_grid_timestamps"), by = "tree_id") %>%
    mutate(interval_minutes = interval_minutes,
           across(c(n_gaps, missing_rows, mean_gap_rows, longest_gap_rows, off_grid_timestamps), ~ replace_na(.x, 0))) %>%
    left_join(count(grid, tree_id, name = "expected_slots"), by = "tree_id") %>%
    mutate(pct_missing = 100 * missing_rows / expected_slots) %>%
    arrange(tree_id)

  list(summary = summary, spans = spans, missing = missing, off_grid = off_grid)
}

# Describe displacement variation on the project clock for one retained set of readings.
summarize_raw_qc <- function(df, tz) {
  # Use the site's calendar day for daily amplitudes.
  daily_amp_tbl <- df %>%
    mutate(day = as.Date(ts, tz = tz)) %>%
    group_by(tree_id, day) %>%
    summarise(amp = max(value) - min(value), .groups = "drop") %>%
    group_by(tree_id) %>%
    summarise(median_daily_amp = median(amp, na.rm = TRUE), .groups = "drop")

  df %>%
    arrange(tree_id, ts) %>%
    group_by(tree_id) %>%
    summarise(
      n                = n(),
      first_val        = first(value),
      last_val         = last(value),
      net_change       = last(value) - first(value),
      range            = max(value) - min(value),
      diff_sd          = sd(diff(value), na.rm = TRUE),
      longest_flat_run = max(rle(value)$lengths),
      .groups          = "drop"
    ) %>%
    left_join(daily_amp_tbl, by = "tree_id") %>%
    arrange(tree_id)
}

empty_precleaning_status <- function() {
  tibble::tibble(
    series_id = character(), file = character(), rows_raw = integer(),
    rows_flag_excluded = integer(),
    rows_without_measurements = integer(), rows_precleaned = integer(),
    status = character(), message = character()
  )
}

format_kept_flags <- function(errflag_keep) {
  paste(sort(unique(errflag_keep)), collapse = ";")
}

precleaning_settings <- function(site_id, tz, errflag_keep) {
  tibble::tibble(
    format_version = "3", site_id = as.character(site_id), project_tz = tz,
    errflag_keep = format_kept_flags(errflag_keep),
    # Record that zero measurements are preserved.
    drop_zero_values = "FALSE"
  )
}

preclean_series_file <- function(file, identity, tz, errflag_keep = NULL) {
  identity <- dplyr::mutate(
    identity, dplyr::across(dplyr::all_of(c("series_id", "site_id", "tree_id", "organ")), as.character)
  )
  status <- tibble::tibble(
    series_id = identity$series_id, file = basename(file), rows_raw = NA_integer_,
    rows_flag_excluded = NA_integer_,
    rows_without_measurements = NA_integer_, rows_precleaned = 0L,
    status = "ok", message = NA_character_
  )

  tryCatch({
    raw <- read_series_file(file)
    status$rows_raw <- nrow(raw)
    # Direct callers can filter an older series file. The 01b_ handoff is already filtered.
    if (!is.null(errflag_keep)) raw <- dplyr::filter(raw, errflag %in% errflag_keep)
    status$rows_flag_excluded <- status$rows_raw - nrow(raw)

    data <- dplyr::transmute(
      raw,
      series_id = identity$series_id, site_id = identity$site_id,
      tree_id = identity$tree_id, organ = identity$organ,
      ts = lubridate::with_tz(ts, .env$tz),
      value = as.numeric(value), temperature = as.numeric(t1),
      errflag = as.numeric(errflag)
    )
    # Keep rows with either measurement.
    status$rows_without_measurements <- sum(is.na(data$value) & is.na(data$temperature))
    data <- dplyr::filter(data, !is.na(value) | !is.na(temperature))
    status$rows_precleaned <- nrow(data)
    if (nrow(data) == 0L) {
      status$status <- "empty"
      status$message <- "No measurements remain after the configured filters."
    }
    list(data = data, status = status)
  }, error = function(e) {
    status$status <- "failed"
    status$message <- conditionMessage(e)
    list(data = empty_precleaned_data(tz), status = status)
  })
}

read_precleaned_checkpoint <- function(directory, settings) {
  data_path <- file.path(directory, "precleaned_data.rds")
  settings_path <- file.path(directory, "precleaning_settings.csv")
  if (!file.exists(data_path) || !file.exists(settings_path)) {
    stop("Missing precleaned checkpoint; run 01c_ first.", call. = FALSE)
  }
  saved_settings <- readr::read_csv(
    settings_path, col_types = readr::cols(.default = readr::col_character())
  )
  if (!identical(names(saved_settings), names(settings)) ||
      !all(purrr::map2_lgl(saved_settings, settings, identical))) {
    stop("Checkpoint version or settings differ. For an older checkpoint or changed error flags, rerun from 01b_. For other checkpoint settings, rerun 01c_ and 02b_.", call. = FALSE)
  }
  data <- readRDS(data_path)
  required <- names(empty_precleaned_data(settings$project_tz))
  if (!is.data.frame(data) || !all(required %in% names(data)) || nrow(data) == 0L) {
    stop("Checkpoint has no usable precleaned data; review 01c_ reports.", call. = FALSE)
  }
  if (!inherits(data$ts, "POSIXct") || anyNA(data$ts) ||
      !identical(attr(data$ts, "tzone"), settings$project_tz)) {
    stop("Precleaned timestamp contract differs; re-run 01c_.", call. = FALSE)
  }
  if (anyDuplicated(dplyr::select(data, series_id, ts))) {
    stop("Precleaned data contain duplicate series/timestamps.", call. = FALSE)
  }
  data
}
