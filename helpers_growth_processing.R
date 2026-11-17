# Shared input selection, batching, saving, and display; package commands live in Rmds.

growth_quantities <- c(
  treenetproc = "treenetproc\ngro_yr (um)",
  dendroanalyst_zero_growth = "dendRoAnalyst\nzero-growth GRO (mm)",
  dendroanalyst_stem_cycle = "dendRoAnalyst\nstem-cycle increment (mm)",
  dendrometer = "dendrometeR\nphase-3 magnitude (um)"
)

stop_growth_workflow <- function(message, step) {
  error <- simpleError(message)
  class(error) <- c("pd2env_workflow_block", class(error))
  attr(error, "processing_step") <- step
  stop(error)
}

call_growth_native <- function(expr) {
  step <- paste(deparse(substitute(expr)[[1]]), collapse = "")
  tryCatch(force(expr), error = function(error) {
    class(error) <- c("pd2env_native_error", class(error))
    attr(error, "processing_step") <- step
    stop(error)
  })
}

read_growth_inputs <- function(packages) {
  read_package_input_settings(packages)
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
    # The wide table also contains timestamps observed only by other series.
    x <- x[!is.na(x$value), , drop = FALSE]
  } else {
    x <- data.frame(ts = as.POSIXct(rownames(input), tz = project_tz), value = input[[id]])
  }
  x <- x[x$ts >= bounds[1] & x$ts <= bounds[2], , drop = FALSE]
  observed <- which(!is.na(x$value))
  if (length(observed) < 2L) stop_growth_workflow("Fewer than two observed measurements in the selected window.", "input coverage")
  x <- x[seq(min(observed), max(observed)), , drop = FALSE]
  if (package != "treenetproc") {
    grid <- seq(x$ts[1], x$ts[nrow(x)], by = expected_raw_sampling_interval_minutes * 60)
    if (any(!x$ts %in% grid)) stop_growth_workflow("Timestamps do not fit the configured raw cadence.", "raw cadence")
  }
  x
}

run_growth_tracks <- function(processors, series_ids = process_series,
                              period = process_period, fill_gaps = fill_package_gaps,
                              quantities = NULL) {
  packages <- unname(package_names[names(processors)])
  if (is.null(period) || length(period) != 2L) stop("Set process_period in 00a_project_settings.Rmd to the comparison window.")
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
  format_status <- readr::read_csv(file.path(package_input_dir, "format_status.csv"),
    col_types = readr::cols(.default = readr::col_character()))
  all_ids <- sort(unique(format_status$series_id[format_status$package %in% packages]))
  if (is.null(series_ids)) series_ids <- all_ids
  if (!length(series_ids) || any(!series_ids %in% all_ids)) stop("process_series contains no usable or unknown series IDs.")
  versions <- stats::setNames(vapply(packages, function(p) as.character(utils::packageVersion(p)), ""), packages)
  if (!is.null(quantities) && length(quantities) != length(packages)) stop("Supply one quantity label per processor.")
  quantity_labels <- stats::setNames(if (is.null(quantities)) packages else unname(quantities), packages)
  results <- list()
  status <- list()
  curves <- list()
  for (id in series_ids) for (package in packages) {
    key <- paste(id, package, sep = "/")
    warnings <- character()
    result <- tryCatch(withCallingHandlers({
      issue <- format_status[format_status$series_id == id & format_status$package == package &
                               format_status$status != "ok", , drop = FALSE]
      if (nrow(issue)) stop_growth_workflow(paste("pd2env input formatting:", issue$message[1]), "input formatting")
      x <- growth_input_series(inputs[[tolower(package)]], package, id, bounds)
      processors[[tolower(package)]](x, id, fill_gaps)
    }, warning = function(warning) {
      warnings <<- c(warnings, conditionMessage(warning))
      invokeRestart("muffleWarning")
    }), error = function(error) error)
    ok <- !inherits(result, "error")
    n_output <- if (ok) sum(is.finite(result$curve$value)) else NA_integer_
    outcome <- if (ok) {
      if (n_output > 0L) "completed" else "no_output"
    } else if (inherits(result, "pd2env_workflow_block")) {
      "workflow_blocked"
    } else if (inherits(result, "pd2env_native_error")) {
      "native_error"
    } else "workflow_error"
    step <- if (ok) NULL else attr(result, "processing_step")
    status[[key]] <- tibble::tibble(series_id = id, package = package,
      status = if (ok) "ok" else "failed", outcome = outcome,
      step = if (is.null(step)) NA_character_ else step,
      n_output = n_output, warnings = if (length(warnings)) paste(unique(warnings), collapse = "\n") else NA_character_,
      message = if (!ok) conditionMessage(result) else if (n_output == 0L) "No relevant native output values returned." else NA_character_)
    if (ok) {
      results[[key]] <- result$native
      curves[[key]] <- dplyr::mutate(result$curve, series_id = id, package = package, method = result$method)
      if (is.null(quantities) && nrow(result$curve)) quantity_labels[package] <- result$curve$quantity[1]
    }
  }
  growth <- if (length(curves)) dplyr::bind_rows(curves) else tibble::tibble(
    ts = as.POSIXct(character(), tz = project_tz), value = double(), output = character(),
    unit = character(), kind = character(), quantity = character(), series_id = character(),
    package = character(), method = character())
  status <- dplyr::bind_rows(status)
  list(status = status, growth = growth, comparison = growth, quantities = quantity_labels,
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
  x <- run$comparison
  bounds <- as.POSIXct(run$settings$period, tz = run$settings$project_tz)
  midpoint <- bounds[1] + as.numeric(difftime(bounds[2], bounds[1], units = "secs")) / 2
  packages <- sort(unique(run$status$package))
  panels <- run$status |>
    dplyr::mutate(series_id = factor(series_id, levels = run$settings$series_ids),
                  package = factor(package, levels = packages), ts = midpoint, value = NA_real_)
  x$series_id <- factor(x$series_id, levels = run$settings$series_ids)
  x$package <- factor(x$package, levels = packages)
  notes <- panels |>
    dplyr::filter(outcome != "completed") |>
    dplyr::mutate(label_y = ifelse(package %in% x$package[is.finite(x$value)], Inf, 0),
                  label = dplyr::case_when(
      outcome == "workflow_blocked" ~ paste("Blocked by pd2env", step, sep = "\n"),
      outcome == "native_error" ~ paste("Native function error", step, sep = "\n"),
      outcome == "no_output" ~ "No relevant native output",
      TRUE ~ "pd2env workflow error"))
  quantity_labels <- stats::setNames(stringr::str_wrap(unname(run$quantities), width = 22), names(run$quantities))
  ggplot2::ggplot(panels, ggplot2::aes(ts, value, colour = package)) +
    ggplot2::geom_blank(na.rm = TRUE) +
    ggplot2::geom_line(data = dplyr::filter(x, kind == "line"), linewidth = 0.6, na.rm = TRUE) +
    ggplot2::geom_point(data = dplyr::filter(x, kind == "point"), size = 1.2, na.rm = TRUE) +
    ggplot2::geom_text(data = notes, ggplot2::aes(x = ts, y = label_y, label = label),
                      inherit.aes = FALSE, vjust = 1.4, size = 2.6) +
    ggplot2::facet_grid(package ~ series_id, scales = "free_y", drop = FALSE,
                        labeller = ggplot2::labeller(package = quantity_labels)) +
    ggplot2::scale_x_datetime(timezone = run$settings$project_tz, limits = bounds,
                               breaks = scales::breaks_pretty(n = 4), date_labels = "%b %d",
                               expand = ggplot2::expansion(mult = 0)) +
    ggplot2::labs(x = paste0("Time (", run$settings$project_tz, ")"),
      y = "Native package output (units in row labels)", colour = NULL,
      subtitle = paste(format(bounds[1], "%Y-%m-%d"), "to", format(bounds[2], "%Y-%m-%d")),
      caption = "Panel notes identify unavailable outputs. Full messages and warnings: processing_status.csv.") +
    ggplot2::theme_bw(base_size = 10) + ggplot2::theme(legend.position = "none",
      strip.text.y = ggplot2::element_text(angle = 0), axis.text.x = ggplot2::element_text(size = 7))
}
