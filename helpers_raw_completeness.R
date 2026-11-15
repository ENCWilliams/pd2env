# Annual completeness for retained observations on the configured sampling grid.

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
  deployments[identity_fields] <- lapply(
    deployments[identity_fields], as.character
  )

  identity_map <- unique(deployments[identity_fields])
  series_key <- paste(identity_map$site_id, identity_map$series_id, sep = "\r")
  if (anyDuplicated(series_key)) {
    stop("A series_id maps to more than one tree/organ identity.", call. = FALSE)
  }

  slots_per_day <- 1440L / expected_interval_minutes
  slot_offsets_seconds <- seq.int(
    0, 1440L - expected_interval_minutes, by = expected_interval_minutes
  ) * 60

  expected_parts <- lapply(seq_len(nrow(deployments)), function(i) {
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
  expected_parts <- expected_parts[!vapply(expected_parts, is.null, logical(1))]
  if (length(expected_parts) == 0L) {
    return(list(
      summary = empty_raw_completeness_summary(),
      off_grid = empty_off_grid_observations(),
      daily = empty_daily_raw_completeness()
    ))
  }

  expected <- do.call(rbind, expected_parts)
  expected_key <- paste(
    expected$site_id, expected$series_id, expected$timestamp_numeric, sep = "\r"
  )
  expected <- expected[!duplicated(expected_key), , drop = FALSE]
  expected$year <- as.integer(format(expected$local_date, "%Y"))

  observations <- as.data.frame(observations, stringsAsFactors = FALSE)
  observations <- observations[
    !is.na(observations[[timestamp_col]]), , drop = FALSE
  ]
  observations[identity_fields] <- lapply(
    observations[identity_fields], as.character
  )

  if (nrow(observations) > 0L) {
    observation_ts <- observations[[timestamp_col]]
    observations$local_date <- as.Date(
      format(observation_ts, "%Y-%m-%d", tz = tz)
    )
    observations$year <- as.integer(format(observation_ts, "%Y", tz = tz))
    observations$minute_of_day <-
      as.integer(format(observation_ts, "%H", tz = tz)) * 60L +
      as.integer(format(observation_ts, "%M", tz = tz))
    observations$second <- as.integer(format(observation_ts, "%S", tz = tz))

    eligible_day_key <- unique(paste(
      expected$site_id, expected$series_id, expected$local_date, sep = "\r"
    ))
    observation_day_key <- paste(
      observations$site_id, observations$series_id,
      observations$local_date, sep = "\r"
    )
    observations$eligible_day <- observation_day_key %in% eligible_day_key
    observations$on_grid <- observations$second == 0L &
      observations$minute_of_day %% expected_interval_minutes == 0L

    off_grid <- observations[
      observations$eligible_day & !observations$on_grid, , drop = FALSE
    ]
    on_grid <- observations[
      observations$eligible_day & observations$on_grid, , drop = FALSE
    ]
  } else {
    off_grid <- observations
    on_grid <- observations
    off_grid$local_date <- as.Date(character())
    off_grid$year <- integer()
    off_grid$minute_of_day <- integer()
    off_grid$second <- integer()
  }

  if (nrow(on_grid) > 0L) {
    observed_key <- unique(paste(
      on_grid$site_id, on_grid$series_id,
      as.numeric(on_grid[[timestamp_col]]), sep = "\r"
    ))
  } else {
    observed_key <- character()
  }
  expected$observed <- paste(
    expected$site_id, expected$series_id,
    expected$timestamp_numeric, sep = "\r"
  ) %in% observed_key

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

  expected$group_key <- paste(
    expected$series_id, expected$site_id, expected$tree_id,
    expected$organ, expected$year, sep = "\r"
  )
  if (nrow(off_grid_output) > 0L) {
    off_grid_output$group_key <- paste(
      off_grid_output$series_id, off_grid_output$site_id,
      off_grid_output$tree_id, off_grid_output$organ,
      off_grid_output$year, sep = "\r"
    )
  }

  groups <- split(expected, expected$group_key, drop = TRUE)
  summary_rows <- lapply(groups, function(group) {
    group <- group[order(group$timestamp_numeric), , drop = FALSE]
    missing <- !group$observed
    missing_slots <- sum(missing)
    missing_run <- longest_regular_run(
      group$timestamp_numeric[missing], expected_interval_minutes * 60
    )

    group_days <- dplyr::filter(
      daily, site_id == group$site_id[1L], series_id == group$series_id[1L],
      as.integer(format(local_date, "%Y")) == group$year[1L]
    )
    full_missing_dates <- group_days$local_date[
      group_days$observed_intervals == 0L &
        group_days$off_grid_observations == 0L
    ]
    off_grid_count <- if (nrow(off_grid_output) == 0L) {
      0L
    } else {
      sum(off_grid_output$group_key == group$group_key[1L])
    }

    data.frame(
      series_id = group$series_id[1L],
      site_id = group$site_id[1L],
      tree_id = group$tree_id[1L],
      organ = group$organ[1L],
      year = group$year[1L],
      coverage_start_date = min(group$local_date),
      coverage_end_date = max(group$local_date),
      expected_interval_minutes = expected_interval_minutes,
      eligible_days = length(unique(group$local_date)),
      expected_intervals = nrow(group),
      observed_intervals = sum(group$observed),
      missing_intervals = missing_slots,
      completeness_fraction = sum(group$observed) / nrow(group),
      any_gap = missing_slots > 0L,
      longest_missing_minutes = missing_run * expected_interval_minutes,
      longest_missing_hours = missing_run * expected_interval_minutes / 60,
      full_missing_days = length(full_missing_dates),
      longest_full_missing_days = longest_regular_run(
        as.numeric(full_missing_dates), 1
      ),
      off_grid_observations = off_grid_count,
      completeness_valid = off_grid_count == 0L,
      stringsAsFactors = FALSE
    )
  })

  summary <- do.call(rbind, summary_rows)
  rownames(summary) <- NULL
  summary <- summary[order(
    summary$site_id, summary$tree_id, summary$organ, summary$year
  ), , drop = FALSE]
  if ("group_key" %in% names(off_grid_output)) {
    off_grid_output$group_key <- NULL
  }

  list(summary = summary, off_grid = off_grid_output, daily = daily)
}
