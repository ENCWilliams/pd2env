# Shared timestamp and grid checks; TOMST timestamps are parsed separately as UTC.
fixed_timezone_offset_minutes <- function(tz) {
  if (!is.character(tz) || length(tz) != 1L || is.na(tz) ||
      !tz %in% OlsonNames() ||
      !grepl("^(UTC|GMT|Etc/UTC|Etc/GMT([+-][0-9]+)?)$", tz)) {
    stop("project_tz must be a fixed zone such as 'Etc/GMT-2' or 'UTC'. ",
         "Daylight-saving zones are not supported.", call. = FALSE)
  }
  offset <- format(as.POSIXct("2000-01-01", tz = "UTC"), tz = tz, format = "%z")
  sign <- if (substr(offset, 1L, 1L) == "-") -1L else 1L
  sign * (as.integer(substr(offset, 2L, 3L)) * 60L +
            as.integer(substr(offset, 4L, 5L)))
}

validate_time_alignment <- function(reso, anchor) {
  if (!is.numeric(reso) || length(reso) != 1L || is.na(reso) ||
      !reso %in% c(30, 60)) {
    stop("reso must be 30 or 60 minutes for the FLUXNET half-hour merge.", call. = FALSE)
  }
  if (!is.character(anchor) || length(anchor) != 1L || is.na(anchor) ||
      !anchor %in% c("start", "end")) {
    stop("fluxnet_interval_anchor must be 'start' or 'end'.", call. = FALSE)
  }
  invisible(TRUE)
}

format_project_iso8601 <- function(x, tz) {
  sub("([+-][0-9]{2})([0-9]{2})$", "\\1:\\2",
      format(x, tz = tz, format = "%Y-%m-%dT%H:%M:%S%z"))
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
