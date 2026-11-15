# Shared input selection, batching, saving, and display; package commands live in Rmds.

read_growth_inputs <- function(packages) {
  settings <- readr::read_csv(file.path(package_input_dir, "input_settings.csv"),
    col_types = readr::cols(.default = readr::col_character()))
  current <- precleaning_settings(site_id, project_tz, errflag_keep, drop_zero_values)
  selected <- strsplit(settings$selected_outputs, ";", fixed = TRUE)[[1]]
  if (!all(packages %in% selected) ||
      settings$package_input_format_version != package_input_format_version ||
      !all(vapply(names(current), function(n) identical(settings[[n]], current[[n]]), logical(1)))) {
    stop("Package inputs are stale or unselected; review 00_ and rerun 01c_/02_ as needed.")
  }
  checksums <- readr::read_csv(file.path(package_input_dir, "checkpoint_checksums.csv"),
    col_types = readr::cols(.default = readr::col_character()))
  if (!identical(stats::setNames(checksums$md5, checksums$file),
                 precleaned_checkpoint_checksums(precleaned_dir))) {
    stop("The checkpoint changed; rerun 02_ before processing.")
  }
  if ("dendrometeR" %in% packages &&
      settings$dendrometer_interval_minutes != as.character(expected_raw_sampling_interval_minutes)) {
    stop("Raw cadence changed; rerun 02_ for dendrometeR.")
  }
  inputs <- stats::setNames(lapply(packages, function(package) {
    readRDS(file.path(package_input_dir, package, "inputs.rds"))
  }), tolower(packages))
  if ("treenetproc" %in% packages) inputs$treenetproc <- inputs$treenetproc$data
  inputs
}

growth_input_series <- function(input, package, id, bounds) {
  if (package == "treenetproc") {
    x <- input[[id]]
    x <- data.frame(ts = as.POSIXct(x$ts, tz = project_tz),
                    value = x[[id]], temperature = x[[paste0(id, "_temp")]])
  } else if (package == "dendRoAnalyst") {
    x <- data.frame(ts = input$Time, value = input[[id]])
  } else {
    x <- data.frame(ts = as.POSIXct(rownames(input), tz = project_tz), value = input[[id]])
  }
  x <- x[x$ts >= bounds[1] & x$ts <= bounds[2], , drop = FALSE]
  observed <- which(!is.na(x$value))
  if (length(observed) < 2L) stop("Fewer than two observed measurements in the selected window.")
  x <- x[seq(min(observed), max(observed)), , drop = FALSE]
  grid <- seq(x$ts[1], x$ts[nrow(x)], by = expected_raw_sampling_interval_minutes * 60)
  if (any(!x$ts %in% grid)) stop("Timestamps do not fit the configured raw cadence.")
  x
}

run_growth_tracks <- function(processors, series_ids = process_series,
                              period = process_period, fill_gaps = fill_package_gaps) {
  packages <- unname(package_names[names(processors)])
  if (is.null(period) || length(period) != 2L) stop("Set process_period in 00_ to one growing-season window.")
  bounds <- as.POSIXct(period, tz = project_tz)
  if (anyNA(bounds) || bounds[1] >= bounds[2]) stop("process_period needs increasing start/end timestamps.")
  for (package in packages) {
    if (!requireNamespace(package, quietly = TRUE)) stop("Install ", package, " in the active R library.")
  }
  # cycle_stats() parses clock labels without a timezone argument.
  old_tz <- Sys.getenv("TZ", unset = NA_character_)
  Sys.setenv(TZ = project_tz)
  on.exit(if (is.na(old_tz)) Sys.unsetenv("TZ") else Sys.setenv(TZ = old_tz), add = TRUE)
  inputs <- read_growth_inputs(packages)
  available <- lapply(packages, function(package) {
    if (package == "treenetproc") names(inputs[[tolower(package)]]) else
      setdiff(names(inputs[[tolower(package)]]), "Time")
  })
  all_ids <- sort(unique(unlist(available)))
  if (is.null(series_ids)) series_ids <- all_ids
  if (!length(series_ids) || any(!series_ids %in% all_ids)) stop("process_series contains no usable or unknown series IDs.")
  versions <- stats::setNames(vapply(packages, function(p) as.character(utils::packageVersion(p)), ""), packages)
  results <- list()
  status <- list()
  curves <- list()
  for (id in series_ids) for (package in packages) {
    key <- paste(id, package, sep = "/")
    result <- tryCatch({
      x <- growth_input_series(inputs[[tolower(package)]], package, id, bounds)
      processors[[tolower(package)]](x, id, fill_gaps)
    }, error = function(e) e)
    ok <- !inherits(result, "error")
    status[[key]] <- tibble::tibble(series_id = id, package = package,
      status = if (ok) "ok" else "failed", message = if (ok) NA_character_ else conditionMessage(result))
    if (ok) {
      results[[key]] <- result$native
      curves[[key]] <- dplyr::mutate(result$curve, series_id = id, package = package, method = result$method)
    }
  }
  growth <- dplyr::bind_rows(curves)
  status <- dplyr::bind_rows(status)
  complete <- status |> dplyr::filter(status == "ok") |>
    dplyr::count(series_id) |> dplyr::filter(n == length(packages))
  comparison <- if (nrow(growth)) dplyr::filter(growth, series_id %in% complete$series_id) else tibble::tibble()
  list(status = status, growth = growth, comparison = comparison,
       results = results, settings = list(site_id = site_id, project_tz = project_tz,
       series_ids = series_ids, period = period, fill_gaps = fill_gaps,
       raw_interval_minutes = expected_raw_sampling_interval_minutes, treenetproc_reso = reso,
       tol_out = tol_out, tol_jump = tol_jump, lowtemp = lowtemp, frost_thr = frost_thr,
       interpol = interpol, versions = versions,
       checkpoint_md5 = precleaned_checkpoint_checksums(precleaned_dir)))
}

save_growth_run <- function(run, directory) {
  dir.create(directory, recursive = TRUE, showWarnings = FALSE)
  saveRDS(run, file.path(directory, "results.rds"))
  readr::write_csv(run$status, file.path(directory, "processing_status.csv"))
  for (name in c("growth", "comparison")) {
    x <- run[[name]]
    if (nrow(x)) x$ts <- format_project_iso8601(x$ts, run$settings$project_tz)
    readr::write_csv(x, file.path(directory, paste0(name, ".csv")))
  }
}

plot_growth_comparison <- function(run) {
  if (!nrow(run$comparison)) stop("No native growth observations from complete method sets; inspect processing_status.csv and native results.")
  x <- run$comparison
  ggplot2::ggplot(x, ggplot2::aes(ts, value, colour = package)) +
    ggplot2::geom_line(data = dplyr::filter(x, kind == "line"), linewidth = 0.6) +
    ggplot2::geom_point(data = dplyr::filter(x, kind == "point"), size = 1.5) +
    ggplot2::facet_grid(quantity ~ series_id, scales = "free_y") +
    ggplot2::labs(x = paste0("Time (", run$settings$project_tz, ")"),
      y = "Native package output (units in row labels)", colour = NULL) +
    ggplot2::theme_bw() + ggplot2::theme(legend.position = "none",
      strip.text.y = ggplot2::element_text(angle = 0))
}
