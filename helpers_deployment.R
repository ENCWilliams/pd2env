# Validate deployment dates and assign observations by point dendrometer and local date.

deployment_metadata_fields <- c(
  "sensor_sn", "tree_id", "organ",
  "install_date", "removal_date", "use_from", "dbh", "dbh_date"
)

validate_deployment_column_map <- function(column_map) {
  stopifnot(
    "deployment_column_map must be a named character vector." =
      is.character(column_map) && !is.null(names(column_map)),
    "deployment_column_map must name every canonical deployment field exactly once." =
      setequal(names(column_map), deployment_metadata_fields) &&
      !anyDuplicated(names(column_map)),
    "Each deployment field must map to one nonempty source column name." =
      !anyNA(column_map) && all(nzchar(column_map)) && !anyDuplicated(column_map)
  )
  invisible(column_map)
}

series_component <- function(x, field) {
  ascii <- iconv(trimws(as.character(x)), from = "", to = "ASCII//TRANSLIT")
  value <- gsub("[^A-Za-z0-9._-]+", "-", ascii)
  value <- gsub("^-+|-+$", "", value)
  bad <- which(is.na(value) | !nzchar(value))
  if (length(bad) > 0L) {
    stop("Could not derive a file-safe series component from ", field,
         " in row(s): ", paste(bad, collapse = ", "), call. = FALSE)
  }
  value
}

add_deployment_series_ids <- function(deployments) {
  required <- c("tree_id", "organ")
  if (!all(required %in% names(deployments))) {
    stop("Cannot derive series_id without tree_id and organ.",
         call. = FALSE)
  }

  # Keep the position in a qualified trunk or branch label.
  organ <- tolower(series_component(deployments$organ, "organ"))
  organ_code <- substr(organ, 1L, 1L)
  position <- stringr::str_match(organ, "^(?:branch|trunk)[._-]+(.+)$")[, 2]
  qualified <- !is.na(position)
  organ_code[qualified] <- paste0(organ_code[qualified], "-", gsub("[._-]+", "-", position[qualified]))
  organ_key <- gsub("[._-]+", "", organ)
  organ_code[organ_key %in% c("branchlower", "bl")] <- "bl"
  organ_code[organ_key %in% c("branchupper", "bu")] <- "bu"

  series_id <- paste0(series_component(deployments$tree_id, "tree_id"), organ_code)
  tuple <- paste(deployments$tree_id, deployments$organ, sep = "\r")
  key <- unique(data.frame(series_id = series_id, tuple = tuple))
  filesystem_id <- tolower(key$series_id)
  collisions <- unique(key$series_id[duplicated(filesystem_id)])
  if (length(collisions) > 0L) {
    stop("Generated series_id collision(s): ", paste(collisions, collapse = ", "),
         ". Different tree/organ combinations share a tree-plus-organ-code name. ",
         "Automatic disambiguation is not yet supported.",
         call. = FALSE)
  }
  if (any(grepl("_temp$", series_id))) {
    stop("A derived series_id may not end in '_temp'.", call. = FALSE)
  }

  deployments$series_id <- series_id
  deployments
}

series_output_filename <- function(series_id) {
  paste0("series_", series_id, "_full_series.csv")
}

get_series_id <- function(path) {
  name <- basename(path)
  matched <- grepl("^series_.+_full_series[.]csv$", name)
  if (!matched) return(NA_character_)
  sub("^series_(.+)_full_series[.]csv$", "\\1", name)
}

parse_deployment_date <- function(x, field, date_format) {
  missing <- is.na(x) | !nzchar(trimws(x))
  parsed <- as.Date(rep(NA_character_, length(x)))
  parsed[!missing] <- as.Date(x[!missing], format = date_format)

  bad <- which(!missing & is.na(parsed))
  if (length(bad) > 0L) {
    stop(
      "Could not parse ", field, " using deployment_date_format = ",
      shQuote(date_format), ". Check metadata row(s): ", paste(bad, collapse = ", "),
      call. = FALSE
    )
  }
  parsed
}

validate_deployment_metadata <- function(deployments) {
  required <- c(deployment_metadata_fields, "site_id")
  missing_fields <- setdiff(required, names(deployments))
  if (length(missing_fields) > 0L) {
    stop("Deployment metadata is missing canonical field(s): ",
         paste(missing_fields, collapse = ", "), call. = FALSE)
  }
  if (nrow(deployments) == 0L) {
    stop("Deployment metadata must contain at least one row.", call. = FALSE)
  }

  required_values <- c("sensor_sn", "site_id", "tree_id", "organ")
  for (field in required_values) {
    bad <- which(is.na(deployments[[field]]) | !nzchar(deployments[[field]]))
    if (length(bad) > 0L) {
      stop("Deployment field ", field, " is missing in row(s): ",
           paste(bad, collapse = ", "), call. = FALSE)
    }
  }
  if (length(unique(deployments$site_id)) != 1L) {
    stop("Deployment metadata must belong to one site_id per run.", call. = FALSE)
  }
  if (!inherits(deployments$install_date, "Date") ||
      !inherits(deployments$removal_date, "Date") ||
      !inherits(deployments$use_from, "Date") ||
      !inherits(deployments$dbh_date, "Date")) {
    stop("Deployment date fields must be Date vectors.", call. = FALSE)
  }
  if (anyNA(deployments$install_date)) {
    stop("install_date is required for every deployment.", call. = FALSE)
  }
  if (!"floor_offset_days" %in% names(deployments) ||
      !is.numeric(deployments$floor_offset_days) ||
      anyNA(deployments$floor_offset_days) ||
      any(!is.finite(deployments$floor_offset_days)) ||
      any(deployments$floor_offset_days < 1) ||
      any(deployments$floor_offset_days != floor(deployments$floor_offset_days))) {
    stop("floor_offset_days must be a positive whole number for every deployment.",
         call. = FALSE)
  }

  bad_removal <- which(
    !is.na(deployments$removal_date) &
      deployments$removal_date <= deployments$install_date
  )
  if (length(bad_removal) > 0L) {
    stop("removal_date must be later than install_date in row(s): ",
         paste(bad_removal, collapse = ", "), call. = FALSE)
  }

  default_start <- deployments$install_date + deployments$floor_offset_days
  bad_use_from <- which(
    !is.na(deployments$use_from) & deployments$use_from < default_start
  )
  if (length(bad_use_from) > 0L) {
    stop("use_from may delay the configured deployment floor, but may not make it earlier. ",
         "Check row(s): ", paste(bad_use_from, collapse = ", "), call. = FALSE)
  }
  bad_use_end <- which(
    !is.na(deployments$use_from) & !is.na(deployments$removal_date) &
      deployments$use_from >= deployments$removal_date
  )
  if (length(bad_use_end) > 0L) {
    stop("use_from must be earlier than removal_date. Check row(s): ",
         paste(bad_use_end, collapse = ", "), call. = FALSE)
  }

  if (!is.numeric(deployments$dbh)) {
    stop("dbh must be a numeric vector.", call. = FALSE)
  }
  dbh_present <- !is.na(deployments$dbh)
  dbh_date_present <- !is.na(deployments$dbh_date)
  bad_dbh_pair <- which(xor(dbh_present, dbh_date_present))
  if (length(bad_dbh_pair) > 0L) {
    stop("dbh and dbh_date must be supplied together. Check row(s): ",
         paste(bad_dbh_pair, collapse = ", "), call. = FALSE)
  }
  bad_dbh <- which(dbh_present &
                     (!is.finite(deployments$dbh) | deployments$dbh <= 0))
  if (length(bad_dbh) > 0L) {
    stop("dbh must be a positive finite number. Check row(s): ",
         paste(bad_dbh, collapse = ", "), call. = FALSE)
  }
  if (!"dbh_unit" %in% names(deployments) ||
      !is.character(deployments$dbh_unit) ||
      anyNA(deployments$dbh_unit) || any(!nzchar(deployments$dbh_unit)) ||
      length(unique(deployments$dbh_unit)) != 1L) {
    stop("dbh_unit must be one shared nonempty unit for all deployments.",
         call. = FALSE)
  }

  measured <- which(dbh_present)
  if (length(measured) > 1L) {
    measurement_key <- paste(
      deployments$tree_id[measured], deployments$dbh_date[measured], sep = "\r"
    )
    duplicate_keys <- unique(measurement_key[duplicated(measurement_key)])
    for (key in duplicate_keys) {
      rows <- measured[measurement_key == key]
      if (length(unique(deployments$dbh[rows])) > 1L) {
        stop("Conflicting dbh values for one tree and dbh_date in row(s): ",
             paste(rows, collapse = ", "), call. = FALSE)
      }
    }
  }

  deployments$effective_start <- dplyr::coalesce(deployments$use_from, default_start)

  # The removal date is the first day a replacement or a move can start.
  windows <- deployments |>
    dplyr::mutate(manifest_row = dplyr::row_number()) |>
    dplyr::arrange(install_date, manifest_row)
  for (fields in list("sensor_sn", c("tree_id", "organ"))) {
    overlap <- windows |>
      dplyr::mutate(previous_row = dplyr::lag(manifest_row), previous_end = dplyr::lag(removal_date),
                    .by = dplyr::all_of(fields)) |>
      dplyr::filter(!is.na(previous_row), is.na(previous_end) | install_date < previous_end) |>
      dplyr::slice_head(n = 1)
    if (!nrow(overlap)) next
    reason <- if (identical(fields, "sensor_sn")) {
      paste0("Sensor ", overlap$sensor_sn, " has two active deployments. Check its installation and removal dates.")
    } else {
      paste0("Sensors ", deployments$sensor_sn[overlap$previous_row], " and ", overlap$sensor_sn,
             " both occupy tree ", overlap$tree_id, ", organ '", overlap$organ, "'. ",
             "For a replacement, check the dates. For separate positions, give each a distinct organ label in the CSV.")
    }
    stop("Deployment CSV data rows ", overlap$previous_row, " and ", overlap$manifest_row,
         " overlap on ", overlap$install_date, ". ", reason, call. = FALSE)
  }

  deployments
}

load_deployment_metadata <- function(path, site_id, column_map, offset_days, dbh_unit,
                                     date_format = "%Y-%m-%d") {
  validate_deployment_column_map(column_map)
  stopifnot(
    "site_id must be one nonempty string." =
      is.character(site_id) && length(site_id) == 1L &&
      !is.na(site_id) && nzchar(trimws(site_id)),
    "deployment_metadata_file must name one existing CSV file." =
      is.character(path) && length(path) == 1L && !is.na(path) && file.exists(path),
    "deployment_metadata_file must have a .csv extension." =
      identical(tolower(tools::file_ext(path)), "csv"),
    "deployment_date_format must be one nonempty format string." =
      is.character(date_format) && length(date_format) == 1L &&
      !is.na(date_format) && nzchar(date_format),
    "floor_offset_days must be one positive whole number." =
      is.numeric(offset_days) && length(offset_days) == 1L &&
      is.finite(offset_days) && offset_days >= 1 && offset_days == floor(offset_days),
    "dbh_unit must be one nonempty string." =
      is.character(dbh_unit) && length(dbh_unit) == 1L &&
      !is.na(dbh_unit) && nzchar(dbh_unit)
  )

  raw <- utils::read.csv(
    path, colClasses = "character", na.strings = c("", "NA"),
    check.names = FALSE, strip.white = TRUE
  )
  if (length(names(raw)) > 0L) {
    names(raw)[1L] <- sub("^\\ufeff", "", names(raw)[1L])
  }

  missing_source_fields <- setdiff(unname(column_map), names(raw))
  if (length(missing_source_fields) > 0L) {
    stop("Deployment CSV is missing mapped source column(s): ",
         paste(missing_source_fields, collapse = ", "), call. = FALSE)
  }

  deployments <- raw[unname(column_map)]
  names(deployments) <- names(column_map)
  deployments <- deployments[deployment_metadata_fields]
  deployments[] <- lapply(deployments, function(x) {
    x <- trimws(as.character(x))
    x[!is.na(x) & !nzchar(x)] <- NA_character_
    x
  })

  for (field in c("install_date", "removal_date", "use_from", "dbh_date")) {
    deployments[[field]] <- parse_deployment_date(
      deployments[[field]], field = field, date_format = date_format
    )
  }
  dbh_missing <- is.na(deployments$dbh)
  dbh <- suppressWarnings(as.numeric(deployments$dbh))
  bad_dbh_parse <- which(!dbh_missing & is.na(dbh))
  if (length(bad_dbh_parse) > 0L) {
    stop("Could not parse dbh as a number. Check metadata row(s): ",
         paste(bad_dbh_parse, collapse = ", "), call. = FALSE)
  }
  deployments$dbh <- dbh
  deployments$site_id <- rep(trimws(site_id), nrow(deployments))
  deployments$deployment_id <- seq_len(nrow(deployments))
  deployments$floor_offset_days <- rep(offset_days, nrow(deployments))
  deployments$dbh_unit <- rep(dbh_unit, nrow(deployments))

  deployments <- validate_deployment_metadata(deployments)
  deployments <- add_deployment_series_ids(deployments)
  deployments[c(
    "deployment_id", "series_id", deployment_metadata_fields, "site_id",
    "dbh_unit", "floor_offset_days", "effective_start"
  )]
}

# Annotate every row so callers can report or filter assignment exclusions.
assign_deployments <- function(data, deployments, tz,
                               timestamp_col = "ts", serial_col = "sensor_sn") {
  deployments <- validate_deployment_metadata(deployments)
  deployments <- add_deployment_series_ids(deployments)
  stopifnot(
    "Provide a data frame of observations." = is.data.frame(data),
    "Observation data must contain the configured timestamp column." =
      timestamp_col %in% names(data),
    "Observation data must contain the configured sensor column." =
      serial_col %in% names(data),
    "Observation timestamps must be POSIXct." =
      inherits(data[[timestamp_col]], "POSIXct"),
    "tz must be one valid IANA timezone name." =
      is.character(tz) && length(tz) == 1L && !is.na(tz) && tz %in% OlsonNames()
  )

  append_fields <- c(
    "deployment_id", "series_id", "site_id", "tree_id", "organ", "install_date",
    "removal_date", "use_from", "dbh", "dbh_date", "dbh_unit",
    "floor_offset_days", "effective_start"
  )
  collisions <- intersect(append_fields, names(data))
  if (length(collisions) > 0L) {
    stop("Observation data already contains deployment output field(s): ",
         paste(collisions, collapse = ", "), call. = FALSE)
  }

  serial <- trimws(as.character(data[[serial_col]]))
  local_date <- as.Date(data[[timestamp_col]], tz = tz)
  match_index <- rep(NA_integer_, nrow(data))

  for (i in seq_len(nrow(deployments))) {
    matches <- !is.na(local_date) & !is.na(serial) &
      serial == deployments$sensor_sn[i] &
      local_date >= deployments$install_date[i] &
      (is.na(deployments$removal_date[i]) |
         local_date < deployments$removal_date[i])

    ambiguous <- which(matches & !is.na(match_index))
    if (length(ambiguous) > 0L) {
      stop("Observation row(s) match more than one deployment: ",
           paste(ambiguous, collapse = ", "), call. = FALSE)
    }
    match_index[matches] <- i
  }

  out <- data
  for (field in append_fields) {
    out[[field]] <- deployments[[field]][match_index]
  }
  out$deployment_local_date <- local_date
  out$deployment_status <- "unmatched_deployment"
  out$deployment_status[is.na(local_date)] <- "missing_timestamp"

  matched <- !is.na(match_index)
  before_use <- matched & local_date < out$effective_start
  out$deployment_status[before_use] <- "before_use_from"
  out$deployment_status[matched & !before_use] <- "retained"
  out$deployment_keep <- out$deployment_status == "retained"
  out
}
