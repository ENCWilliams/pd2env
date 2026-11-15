# Build the shared package-independent checkpoint.

package_input_format_version <- "4"

# Lowercase workflow keys map to the installed package names.
package_names <- c(treenetproc = "treenetproc", dendroanalyst = "dendRoAnalyst",
                   dendrometer = "dendrometeR")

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

empty_precleaned_data <- function(tz) {
  tibble::tibble(
    series_id = character(), site_id = character(), tree_id = character(),
    organ = character(), ts = as.POSIXct(character(), tz = tz),
    value = double(), temperature = double(), errflag = double()
  )
}

empty_precleaning_status <- function() {
  tibble::tibble(
    series_id = character(), file = character(), rows_raw = integer(),
    rows_flag_excluded = integer(), zero_values_replaced = integer(),
    rows_without_measurements = integer(), rows_precleaned = integer(),
    status = character(), message = character()
  )
}

precleaning_settings <- function(site_id, tz, errflag_keep, drop_zero_values) {
  tibble::tibble(
    format_version = "2", site_id = as.character(site_id), project_tz = tz,
    errflag_keep = paste(sort(unique(errflag_keep)), collapse = ";"),
    drop_zero_values = as.character(drop_zero_values)
  )
}

preclean_series_file <- function(file, identity, tz, errflag_keep,
                                drop_zero_values = FALSE) {
  identity <- dplyr::mutate(
    identity, dplyr::across(dplyr::all_of(c("series_id", "site_id", "tree_id", "organ")), as.character)
  )
  status <- tibble::tibble(
    series_id = identity$series_id, file = basename(file), rows_raw = NA_integer_,
    rows_flag_excluded = NA_integer_, zero_values_replaced = NA_integer_,
    rows_without_measurements = NA_integer_, rows_precleaned = 0L,
    status = "ok", message = NA_character_
  )

  tryCatch({
    raw <- read_raw_file(file)
    if (is.null(raw) || nrow(raw) == 0L) stop("No well-formed observations.")
    status$rows_raw <- nrow(raw)
    raw <- dplyr::filter(raw, errflag %in% errflag_keep)
    status$rows_flag_excluded <- status$rows_raw - nrow(raw)

    data <- dplyr::transmute(
      raw,
      series_id = identity$series_id, site_id = identity$site_id,
      tree_id = identity$tree_id, organ = identity$organ,
      ts = lubridate::with_tz(ts, .env$tz),
      value = as.numeric(value), temperature = as.numeric(t1),
      errflag = as.numeric(errflag)
    )
    status$zero_values_replaced <- if (drop_zero_values) {
      sum(data$value == 0, na.rm = TRUE)
    } else {
      0L
    }
    if (drop_zero_values) data <- dplyr::mutate(data, value = dplyr::na_if(value, 0))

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
    stop("Precleaning settings changed; re-run 01c_ and then 02_.", call. = FALSE)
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
