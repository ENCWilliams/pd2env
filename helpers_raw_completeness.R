# Annual completeness for retained observations on the configured sampling grid.

# Integer slots fall on the configured grid anchored at site-local midnight.
raw_grid_slot <- function(ts, interval_minutes, utc_offset_minutes) {
  (as.numeric(ts) / 60 + utc_offset_minutes) / interval_minutes
}

validate_expected_raw_sampling_interval <- function(interval_minutes) {
  valid <- is.numeric(interval_minutes) &&
    length(interval_minutes) == 1L &&
    !is.na(interval_minutes) &&
    is.finite(interval_minutes) &&
    interval_minutes > 0 &&
    interval_minutes == floor(interval_minutes) &&
    1440 %% interval_minutes == 0

  if (!valid) {
    stop(
      paste(
        "expected_raw_sampling_interval_minutes must be one positive whole",
        "number that divides 1,440."
      ),
      call. = FALSE
    )
  }
  invisible(as.integer(interval_minutes))
}

empty_raw_completeness_summary <- function() {
  data.frame(
    series_id = character(), site_id = character(), tree_id = character(),
    organ = character(), year = integer(),
    coverage_start_date = as.Date(character()),
    coverage_end_date = as.Date(character()),
    expected_interval_minutes = integer(), eligible_days = integer(),
    expected_intervals = integer(),
    observed_intervals = integer(), missing_intervals = integer(),
    completeness_fraction = numeric(), any_gap = logical(),
    longest_missing_minutes = integer(), longest_missing_hours = numeric(),
    full_missing_days = integer(), longest_full_missing_days = integer(),
    off_grid_observations = integer(), completeness_valid = logical(),
    stringsAsFactors = FALSE
  )
}

empty_off_grid_observations <- function() {
  data.frame(
    series_id = character(), site_id = character(), tree_id = character(),
    organ = character(), year = integer(), timestamp_utc = character(),
    timestamp_local = character(), local_date = as.Date(character()),
    minute_of_day = integer(), second = integer(),
    expected_interval_minutes = integer(),
    stringsAsFactors = FALSE
  )
}

empty_daily_raw_completeness <- function() {
  data.frame(
    series_id = character(), site_id = character(), tree_id = character(),
    organ = character(), local_date = as.Date(character()),
    expected_intervals = integer(), observed_intervals = integer(),
    missing_fraction = numeric(), off_grid_observations = integer(),
    stringsAsFactors = FALSE
  )
}

longest_regular_run <- function(values, step) {
  values <- sort(unique(values[!is.na(values)]))
  if (length(values) == 0L) return(0L)
  run_id <- cumsum(c(TRUE, diff(values) != step))
  as.integer(max(tabulate(run_id)))
}

compute_annual_raw_completeness <- function(
    observations, deployments, coverage_end_date,
    expected_interval_minutes, tz, timestamp_col = "ts") {
  expected_interval_minutes <-
    validate_expected_raw_sampling_interval(expected_interval_minutes)
  identity_fields <- c("series_id", "site_id", "tree_id", "organ")
  deployment_fields <- c(identity_fields, "effective_start", "removal_date")
  observation_fields <- c(identity_fields, timestamp_col)

  if (!is.data.frame(deployments) ||
      !all(deployment_fields %in% names(deployments))) {
    stop("Deployments must contain series identity and eligible date bounds.",
         call. = FALSE)
  }
  if (!is.data.frame(observations) ||
      !all(observation_fields %in% names(observations))) {
    stop("Observations must contain series identity and timestamps.",
         call. = FALSE)
  }
  if (!inherits(observations[[timestamp_col]], "POSIXct")) {
    stop("Observation timestamps must be POSIXct.", call. = FALSE)
  }
  if (!is.character(tz) || length(tz) != 1L || is.na(tz) ||
      !tz %in% OlsonNames()) {
    stop("tz must be one valid IANA timezone name.", call. = FALSE)
  }

  coverage_end_date <- as.Date(coverage_end_date)
  if (length(coverage_end_date) != 1L || is.na(coverage_end_date)) {
    stop("coverage_end_date must be one nonmissing date.", call. = FALSE)
  }

  deployments <- as.data.frame(deployments, stringsAsFactors = FALSE)
  deployments$effective_start <- as.Date(deployments$effective_start)
  deployments$removal_date <- as.Date(deployments$removal_date)
  if (anyNA(deployments$effective_start)) {
    stop("Every deployment must have an effective_start date.", call. = FALSE)
  }
  deployments <- dplyr::mutate(
    deployments, dplyr::across(dplyr::all_of(identity_fields), as.character)
  )

  identity_map <- dplyr::distinct(deployments, dplyr::across(dplyr::all_of(identity_fields)))
  if (anyDuplicated(dplyr::select(identity_map, site_id, series_id))) {
    stop("A series_id maps to more than one tree/organ identity.", call. = FALSE)
  }

  slots_per_day <- 1440L / expected_interval_minutes
  slot_offsets_seconds <- seq.int(
    0, 1440L - expected_interval_minutes, by = expected_interval_minutes
  ) * 60

  expected_parts <- purrr::map(seq_len(nrow(deployments)), function(i) {
    row <- deployments[i, , drop = FALSE]
    end_date <- if (is.na(row$removal_date)) {
      coverage_end_date
    } else {
      row$removal_date
    }
    start_date <- row$effective_start
    if (end_date <= start_date) return(NULL)

    days <- seq(start_date, end_date - 1, by = "day")
    midnight <- as.POSIXct(
      paste(format(days, "%Y-%m-%d"), "00:00:00"), tz = tz
    )
    timestamp_numeric <- rep(as.numeric(midnight), each = slots_per_day) +
      rep(slot_offsets_seconds, times = length(days))

    data.frame(
      series_id = rep(row$series_id, length(timestamp_numeric)),
      site_id = rep(row$site_id, length(timestamp_numeric)),
      tree_id = rep(row$tree_id, length(timestamp_numeric)),
      organ = rep(row$organ, length(timestamp_numeric)),
      local_date = as.Date(
        rep(as.numeric(days), each = slots_per_day), origin = "1970-01-01"
      ),
      timestamp_numeric = timestamp_numeric,
      stringsAsFactors = FALSE
    )
  })
  expected_parts <- purrr::compact(expected_parts)
  if (length(expected_parts) == 0L) {
    return(list(
      summary = empty_raw_completeness_summary(),
      off_grid = empty_off_grid_observations(),
      daily = empty_daily_raw_completeness()
    ))
  }

  expected <- dplyr::bind_rows(expected_parts) |>
    dplyr::distinct(site_id, series_id, timestamp_numeric, .keep_all = TRUE) |>
    dplyr::mutate(year = as.integer(format(local_date, "%Y")))

  observations <- as.data.frame(observations, stringsAsFactors = FALSE) |>
    dplyr::filter(!is.na(.data[[timestamp_col]])) |>
    dplyr::mutate(dplyr::across(dplyr::all_of(identity_fields), as.character))

  observation_ts <- observations[[timestamp_col]]
  observations <- dplyr::mutate(
    observations,
    local_date = as.Date(format(observation_ts, "%Y-%m-%d", tz = .env$tz)),
    year = as.integer(format(observation_ts, "%Y", tz = .env$tz)),
    minute_of_day = as.integer(format(observation_ts, "%H", tz = .env$tz)) * 60L +
      as.integer(format(observation_ts, "%M", tz = .env$tz)),
    second = as.integer(format(observation_ts, "%S", tz = .env$tz)),
    on_grid = second == 0L & minute_of_day %% expected_interval_minutes == 0L
  ) |>
    dplyr::semi_join(expected, by = c("site_id", "series_id", "local_date"))
  off_grid <- dplyr::filter(observations, !on_grid)
  on_grid <- dplyr::filter(observations, on_grid)

  observed_slots <- on_grid |>
    dplyr::transmute(site_id, series_id, timestamp_numeric = as.numeric(.data[[timestamp_col]])) |>
    dplyr::distinct() |>
    dplyr::mutate(observed = TRUE)
  expected <- expected |>
    dplyr::left_join(observed_slots, by = c("site_id", "series_id", "timestamp_numeric")) |>
    dplyr::mutate(observed = tidyr::replace_na(observed, FALSE))

  if (nrow(off_grid) > 0L) {
    off_grid_output <- data.frame(
      series_id = off_grid$series_id,
      site_id = off_grid$site_id,
      tree_id = off_grid$tree_id,
      organ = off_grid$organ,
      year = off_grid$year,
      timestamp_utc = format(
        off_grid[[timestamp_col]], "%Y-%m-%d %H:%M:%S", tz = "UTC"
      ),
      timestamp_local = format(
        off_grid[[timestamp_col]], "%Y-%m-%d %H:%M:%S", tz = tz
      ),
      local_date = off_grid$local_date,
      minute_of_day = off_grid$minute_of_day,
      second = off_grid$second,
      expected_interval_minutes = rep(
        expected_interval_minutes, nrow(off_grid)
      ),
      stringsAsFactors = FALSE
    )
  } else {
    off_grid_output <- empty_off_grid_observations()
  }

  daily_fields <- c(identity_fields, "local_date")
  daily <- dplyr::summarise(
    expected,
    expected_intervals = dplyr::n(),
    observed_intervals = sum(observed),
    missing_fraction = mean(!observed),
    .by = dplyr::all_of(daily_fields)
  )
  daily_off_grid <- dplyr::summarise(
    off_grid_output,
    off_grid_observations = dplyr::n(),
    .by = dplyr::all_of(daily_fields)
  )
  daily <- dplyr::left_join(daily, daily_off_grid, by = daily_fields)
  daily$off_grid_observations <- tidyr::replace_na(
    daily$off_grid_observations, 0L
  )

  # Summarise expected slots, then attach whole-day gaps and off-grid counts.
  annual_fields <- c(identity_fields, "year")
  daily_annual <- daily |>
    dplyr::mutate(year = as.integer(format(local_date, "%Y")),
                  fully_missing = observed_intervals == 0L & off_grid_observations == 0L) |>
    dplyr::summarise(
      full_missing_days = sum(fully_missing),
      longest_full_missing_days = longest_regular_run(as.numeric(local_date[fully_missing]), 1),
      .by = c(site_id, series_id, year)
    )
  annual_off_grid <- off_grid_output |>
    dplyr::count(dplyr::across(dplyr::all_of(annual_fields)), name = "off_grid_observations")
  summary <- expected |>
    dplyr::group_by(dplyr::across(dplyr::all_of(annual_fields))) |>
    dplyr::summarise(
      coverage_start_date = min(local_date),
      coverage_end_date = max(local_date),
      expected_interval_minutes = .env$expected_interval_minutes,
      eligible_days = dplyr::n_distinct(local_date),
      expected_intervals = dplyr::n(),
      observed_intervals = sum(observed),
      missing_intervals = sum(!observed),
      completeness_fraction = observed_intervals / expected_intervals,
      any_gap = missing_intervals > 0L,
      longest_missing_minutes = longest_regular_run(
        timestamp_numeric[!observed], .env$expected_interval_minutes * 60
      ) * .env$expected_interval_minutes,
      longest_missing_hours = longest_missing_minutes / 60,
      .groups = "drop"
    ) |>
    dplyr::left_join(daily_annual, by = c("site_id", "series_id", "year")) |>
    dplyr::left_join(annual_off_grid, by = annual_fields) |>
    dplyr::mutate(off_grid_observations = tidyr::replace_na(off_grid_observations, 0L),
                  completeness_valid = off_grid_observations == 0L) |>
    as.data.frame()
  summary <- summary[order(
    summary$site_id, summary$tree_id, summary$organ, summary$year
  ), , drop = FALSE]

  list(summary = summary, off_grid = off_grid_output, daily = daily)
}
