# Read the signed site offset in minutes. Older settings used R's reversed Etc/GMT signs.
fixed_timezone_offset_minutes <- function(tz) {
  if (is.character(tz) && length(tz) == 1L && !is.na(tz)) {
    if (tz %in% c("UTC", "GMT", "Etc/UTC", "Etc/GMT")) return(0L)
    if (grepl("^Etc/GMT[+-][0-9]+$", tz) && tz %in% OlsonNames()) {
      return(-60L * as.integer(sub("^Etc/GMT", "", tz)))
    }
    parts <- strcapture("^UTC([+-])([0-9]{1,2})(?::?(00|15|30|45))?$", tz,
                        list(sign = "", hours = integer(), minutes = integer()), perl = TRUE)
    if (!is.na(parts$hours)) {
      minutes <- parts$hours * 60L + dplyr::coalesce(parts$minutes, 0L)
      if (parts$sign == "-") minutes <- -minutes
      if (minutes >= -720L && minutes <= 840L) return(minutes)
    }
  }
  stop("Set project_tz in 00a_edit_site_settings.Rmd to the site's fixed zone from UTC-12 to UTC+14 in 15-minute steps, for example 'UTC', 'UTC-3:30' or 'UTC+05:45'.", call. = FALSE)
}

# R and lubridate can both read a named zone file. Add the fractional offset to a session copy of the timezone database.
register_fixed_timezone <- function(minutes) {
  zone_dir <- file.path(tempdir(), "pd2env-zoneinfo")
  if (!dir.exists(zone_dir)) {
    sources <- c(Sys.getenv("TZDIR"), file.path(R.home("share"), "zoneinfo"),
                 "/usr/share/zoneinfo", "/var/db/timezone/zoneinfo")
    source_dir <- sources[nzchar(sources) & file.exists(file.path(sources, "UTC"))][1]
    if (is.na(source_dir)) stop("Could not find R's timezone database for this session.", call. = FALSE)
    fs::dir_copy(source_dir, zone_dir)
  }

  sign <- if (minutes < 0) "-" else "+"
  label <- sprintf("%s%02d%02d", sign, abs(minutes) %/% 60L, abs(minutes) %% 60L)
  zone <- paste0("UTC", label)
  # A fixed TZif file has one offset in seconds, one label and no clock changes (RFC 9636, sections 3.1 and 3.2).
  abbreviation <- charToRaw(label)
  counts <- c(0L, 0L, 0L, 0L, 1L, length(abbreviation) + 1L)
  header <- c(charToRaw("TZif"), raw(16), writeBin(counts, raw(), endian = "big"))
  record <- c(writeBin(as.integer(minutes * 60), raw(), endian = "big"), raw(2), abbreviation, raw(1))
  writeBin(c(header, record), file.path(zone_dir, zone))
  Sys.setenv(TZDIR = zone_dir)
  zone
}

# Keep the installed names for whole hours and existing settings so saved timestamps keep their timezone.
project_timezone_name <- function(setting, minutes) {
  if (!startsWith(setting, "UTC")) return(setting)
  if (minutes == 0L) return("UTC")
  if (minutes %% 60L == 0L) return(sprintf("Etc/GMT%+d", -(minutes %/% 60L)))
  register_fixed_timezone(minutes)
}

treenetproc_resolution <- function(reso, recording_interval) {
  if (is.null(reso)) return(recording_interval)
  if (!is.numeric(reso) || length(reso) != 1L || is.na(reso) ||
      !is.finite(reso) || reso <= 0 || reso != floor(reso)) {
    stop("In 02c_edit_package_settings.Rmd, set reso to NULL or one positive whole number of minutes.", call. = FALSE)
  }
  reso
}

validate_fluxnet_anchor <- function(anchor) {
  if (!is.character(anchor) || length(anchor) != 1L || is.na(anchor) ||
      !anchor %in% c("start", "end")) {
    stop("fluxnet_interval_anchor must be 'start' or 'end'.", call. = FALSE)
  }
  invisible(TRUE)
}

validate_merge_resolution <- function(merge_reso) {
  if (!is.numeric(merge_reso) || length(merge_reso) != 1L || is.na(merge_reso) ||
      !merge_reso %in% c(30, 60)) {
    stop("merge_reso must be 30 or 60 minutes for FLUXNET boundary-point selection.", call. = FALSE)
  }
  invisible(TRUE)
}

format_project_iso8601 <- function(x, tz) {
  sub("([+-][0-9]{2})([0-9]{2})$", "\\1:\\2",
      format(x, tz = tz, format = "%Y-%m-%dT%H:%M:%S%z"))
}

# Check the supplied path before a weather run tries to read it.
validate_fluxnet_input_file <- function(path) {
  hint <- "Set fluxnet_input_file in 00a_edit_site_settings.Rmd to the half-hourly FLUXNET CSV, including its filename."
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(trimws(path))) {
    stop(hint, call. = FALSE)
  }
  if (dir.exists(path)) {
    stop("fluxnet_input_file points to a folder: ", path, "\n", hint, call. = FALSE)
  }
  if (!file.exists(path)) {
    stop("The file named by fluxnet_input_file does not exist: ", path, "\n", hint, call. = FALSE)
  }
  invisible(TRUE)
}

# Read the selected FLUXNET half-hours on the project clock for optional notebook views.
read_tower_weather <- function(path, bounds, tz, offset_minutes) {
  columns <- if (is.null(path)) {
    message("Set fluxnet_input_file in 00a_ to include tower weather.")
    NULL
  } else {
    validate_fluxnet_input_file(path)
    tryCatch({
      reader <- reticulate::import_from_path("combine_amf_dendro", path = here::here("python"))
      reader$read_qc_weather(as.character(path), as.integer(offset_minutes),
                             as.numeric(bounds[1]), as.numeric(bounds[2]))
    }, error = function(e) {
      warning("Could not read tower weather from ", path, ". Optional FLUXNET review skipped.\n",
              conditionMessage(e), call. = FALSE)
      NULL
    })
  }
  tibble::tibble(
    interval_start = lubridate::as_datetime(as.numeric(columns$interval_start), tz = tz),
    interval_end = lubridate::as_datetime(as.numeric(columns$interval_end), tz = tz),
    precip = as.numeric(columns$precip), precip_qc = as.numeric(columns$precip_qc),
    air_temp = as.numeric(columns$air_temp), air_temp_qc = as.numeric(columns$air_temp_qc),
    vpd = as.numeric(columns$vpd), vpd_qc = as.numeric(columns$vpd_qc),
    relative_humidity = as.numeric(columns$relative_humidity)
  )
}

# Pair measured tower air temperature with complete sets of scheduled T1 readings.
pair_sensor_tower_temperature <- function(sensor_temperature, weather, raw_interval_minutes) {
  if (!nrow(weather)) return(tibble::tibble())
  measured_tower <- dplyr::filter(weather, air_temp_qc == 0, is.finite(air_temp))
  matched <- sensor_temperature |>
    dplyr::filter(is.finite(t1)) |>
    dplyr::mutate(interval_start = lubridate::floor_date(ts, "30 minutes")) |>
    dplyr::inner_join(dplyr::select(measured_tower, interval_start, air_temp), by = "interval_start")
  if (!nrow(matched)) return(tibble::tibble())

  slots <- tibble::tibble(ts = seq(lubridate::floor_date(min(measured_tower$interval_start), "day"),
                                  max(measured_tower$interval_end), by = raw_interval_minutes * 60)) |>
    dplyr::mutate(interval_start = lubridate::floor_date(ts, "30 minutes")) |>
    dplyr::add_count(interval_start, name = "expected")
  matched |>
    dplyr::inner_join(slots, by = c("ts", "interval_start")) |>
    dplyr::add_count(series_id, ts, name = "readings_at_time") |>
    dplyr::filter(readings_at_time == 1L) |>
    dplyr::summarise(mean_t1 = mean(t1), readings = dplyr::n(),
                     .by = c(series_id, interval_start, air_temp, expected)) |>
    dplyr::filter(readings == expected) |>
    dplyr::select(series_id, interval_start, mean_t1, air_temp)
}

# Keep a single measured precipitation total and its source boundaries for each tower half-hour.
tower_precipitation_intervals <- function(weather) {
  dplyr::transmute(weather, interval_start, interval_end, precip_qc,
    precipitation_mm = dplyr::if_else(precip_qc == 0 & is.finite(precip) & precip >= 0, precip, NA_real_),
    precipitation_state = dplyr::case_when(precipitation_mm > 0 ~ "Wet", precipitation_mm == 0 ~ "Zero", .default = "Unknown"))
}

validate_stage_cadence <- function(data, reso) {
  series <- if ("series" %in% names(data)) data$series else rep("all", nrow(data))
  for (rows in split(seq_len(nrow(data)), series)) {
    seconds <- sort(as.numeric(data$ts[rows]))
    if (anyNA(seconds)) stop("Stage timestamps contain missing values.", call. = FALSE)
    steps <- diff(seconds)
    if (length(steps) &&
        (any(steps <= 0 | steps %% (reso * 60) != 0) ||
         !any(steps == reso * 60))) {
      stop("Saved stage cadence does not match reso = ", reso,
           ". Re-run 03a_ onward with the current settings.", call. = FALSE)
    }
  }
  invisible(TRUE)
}
