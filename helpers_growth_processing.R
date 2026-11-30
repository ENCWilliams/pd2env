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
    x <- input %>%
      filter(series %in% c(id, paste0(id, "_temp"))) %>%
      transmute(ts = as.POSIXct(ts, format = "%Y-%m-%d %H:%M:%S", tz = project_tz),
                channel = if_else(series == id, "value", "temperature"), reading = value) %>%
      pivot_wider(names_from = channel, values_from = reading)
  } else if (package == "dendRoAnalyst") {
    x <- data.frame(ts = input$Time, value = input[[id]])
    # The wide table also contains timestamps observed only by other series.
    x <- x[!is.na(x$value), , drop = FALSE]
  } else {
    x <- data.frame(ts = as.POSIXct(rownames(input), tz = project_tz), value = input[[id]])
  }
  if (!is.null(bounds)) x <- x[x$ts >= bounds[1] & x$ts <= bounds[2], , drop = FALSE]
  observed <- which(!is.na(x$value))
  if (length(observed) < 2L) stop_growth_workflow("Fewer than two observed measurements in the selected window.", "input coverage")
  x <- x[seq(min(observed), max(observed)), , drop = FALSE]
  if (package != "treenetproc") {
    grid <- seq(x$ts[1], x$ts[nrow(x)], by = expected_raw_sampling_interval_minutes * 60)
    if (any(!x$ts %in% grid)) stop_growth_workflow("Timestamps do not fit the configured raw cadence.", "raw cadence")
  }
  x
}

# Record the source of a route's observations so 04 can compare the saved batches.
growth_batch_settings <- function(series_ids, period, checkpoint_md5) {
  list(site_id = site_id, project_tz = project_tz, series_ids = series_ids,
       period = period, checkpoint_md5 = checkpoint_md5)
}

# Full-record runs use their saved export span for plot axes and tower weather.
growth_view_bounds <- function(settings) {
  as.POSIXct(settings$period %||% settings$input_span, tz = settings$project_tz)
}

# Match a package's saved weather-review batch to the current export selection.
growth_weather_batch <- function(package_name) {
  ids <- process_series
  if (is.null(ids)) {
    format_status <- readr::read_csv(file.path(package_input_dir, "format_status.csv"),
                                     col_types = readr::cols(.default = readr::col_character()))
    ids <- format_status$series_id[format_status$package == package_name]
  }
  growth_batch_settings(ids, process_period, precleaned_checkpoint_checksums(precleaned_dir))
}

# Use the package's phase windows to summarize each variable and count its available half-hours.
phase_climate_summary <- function(phases, method, climate, tz) {
  cycle_name <- if (method == "zero_growth") "ZG_cycle" else "SC_cycle"
  cycles <- phases[[cycle_name]]
  if (is.null(cycles) || !nrow(cycles)) {
    empty_time <- as.POSIXct(character(), tz = tz)
    cycles <- tibble(Phases = integer(), Start = empty_time, End = empty_time)
  }
  if (nrow(cycles) && !is.null(climate)) {
    cycles <- dendRoAnalyst::dm_add_climate(phases, climate, scale = "phase",
      mean_vars = c("air_temp", "vpd", "relative_humidity"),
      sum_vars = c("air_temp_available", "vpd_available", "relative_humidity_available"))[[cycle_name]]
  } else {
    cycles <- mutate(cycles, air_temp_mean_phase = NA_real_, vpd_mean_phase = NA_real_,
                    relative_humidity_mean_phase = NA_real_, air_temp_available_sum_phase = 0L,
                    vpd_available_sum_phase = 0L, relative_humidity_available_sum_phase = 0L)
  }
  transmute(cycles, phase = Phases, phase_start = Start, phase_end = End,
            mean_air_temp_c = air_temp_mean_phase, temperature_half_hours = coalesce(air_temp_available_sum_phase, 0L),
            mean_vpd_hpa = vpd_mean_phase, vpd_half_hours = coalesce(vpd_available_sum_phase, 0L),
            mean_relative_humidity_percent = relative_humidity_mean_phase,
            relative_humidity_half_hours = coalesce(relative_humidity_available_sum_phase, 0L))
}

run_growth_tracks <- function(processors, series_ids = process_series,
                              period = process_period, fill_gaps = FALSE,
                              quantities = NULL) {
  packages <- unname(package_names[names(processors)])
  bounds <- package_input_selection(NULL, period, project_tz)$bounds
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
  batch <- growth_batch_settings(series_ids, period, precleaned_checkpoint_checksums(precleaned_dir))
  if (is.null(period)) {
    # The export includes coverage even for series that return no phase results.
    coverage <- readr::read_csv(file.path(package_input_dir, "export_coverage.csv"),
      col_types = readr::cols_only(series_id = readr::col_character(),
                                   first_ts = readr::col_datetime(), last_ts = readr::col_datetime())) |>
      dplyr::filter(series_id %in% .env$series_ids)
    batch$input_span <- lubridate::with_tz(range(coverage$first_ts, coverage$last_ts), project_tz)
  }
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
      issue <- dplyr::filter(format_status, series_id == .env$id,
                             package == .env$package, status != "ok")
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
       results = results, settings = c(batch, list(fill_gaps = fill_gaps,
       raw_interval_minutes = expected_raw_sampling_interval_minutes, versions = versions)))
}

# A missing or interrupted handoff identifies the producing notebook.
read_growth_source <- function(path, stage) {
  if (!file.exists(path)) stop("Missing ", basename(path), ". Run ", stage, " to create it.", call. = FALSE)
  run <- tryCatch(readRDS(path), error = function(e) {
    stop("Run ", stage, " to produce a readable ", basename(path), ". ", conditionMessage(e), call. = FALSE)
  })
  if (!is.list(run) || !is.list(run$settings) || !length(run$settings$checkpoint_md5)) {
    stop("Incomplete saved batch. Rerun ", stage, " before 04_.", call. = FALSE)
  }
  run
}

check_growth_batch <- function(settings, expected, stage) {
  if (!identical(settings$site_id, expected$site_id) ||
      !identical(settings$project_tz, expected$project_tz) ||
      !identical(settings$checkpoint_md5, expected$checkpoint_md5) ||
      !setequal(settings$series_ids, expected$series_ids) ||
      !identical(as.numeric(as.POSIXct(settings$period, tz = expected$project_tz)),
                 as.numeric(as.POSIXct(expected$period, tz = expected$project_tz)))) {
    stop("Saved site, time zone, series, period or checkpoint differs. Rerun ",
         stage, " for the selected batch.", call. = FALSE)
  }
}

read_method_run <- function(path, stage, expected, quantity) {
  run <- read_growth_source(path, stage)
  check_growth_batch(run$settings, expected, stage)
  if (!identical(unname(run$quantities), unname(quantity)) ||
      !all(c("series_id", "package", "outcome", "step") %in% names(run$status)) ||
      !all(c("ts", "value", "unit", "output", "kind", "package", "series_id") %in% names(run$comparison)) ||
      !inherits(run$comparison$ts, "POSIXt") ||
      !identical(unique(run$status$package), names(run$quantities)) ||
      !setequal(run$status$series_id, expected$series_ids) ||
      anyDuplicated(run$status$series_id)) {
    stop("Missing method or series outcomes in ", basename(path), ". Rerun ", stage, ".", call. = FALSE)
  }
  run
}

# A failed correction can leave an older L2 file in the same directory.
reviewed_l2_files <- function(review, directory) {
  if (!all(c("tree_id", "status", "message", "file", "md5") %in% names(review$status)) ||
      !setequal(review$status$tree_id, review$settings$series_ids) ||
      anyDuplicated(review$status$tree_id) ||
      !all(review$status$status %in% c("corrected", "unchanged", "failed"))) {
    stop("Incomplete review outcomes. Rerun the 03a_ corrections section.", call. = FALSE)
  }
  files <- dplyr::filter(review$status, status %in% c("corrected", "unchanged"))
  files$path <- file.path(directory, files$file)
  if (anyNA(files$md5) || !identical(unname(tools::md5sum(files$path)), files$md5)) {
    stop("A reviewed L2 file is missing or has changed. Rerun the 03a_ corrections section.", call. = FALSE)
  }
  files
}

read_reviewed_growth <- function(review, directory) {
  files <- reviewed_l2_files(review, directory)
  native <- purrr::map2(files$path, files$tree_id, function(path, id) {
    l2 <- readRDS(path)
    if (!all(c("series", "ts", "gro_yr") %in% names(l2)) ||
        !inherits(l2$ts, "POSIXct") || !is.numeric(l2$gro_yr) ||
        (nrow(l2) && !id %in% l2$series)) {
      stop("Incompatible reviewed growth in ", basename(path), ". Rerun 03a_.", call. = FALSE)
    }
    l2
  })
  names(native) <- files$tree_id
  curves <- purrr::imap(native, function(l2, id) {
    dplyr::filter(l2, series == id) |>
      dplyr::transmute(ts, value = gro_yr, output = "gro_yr", unit = "um", kind = "line",
                       quantity = growth_quantities[["treenetproc"]], series_id = id,
                       package = "treenetproc", method = "treenetproc: reviewed L2")
  })
  counts <- purrr::map_int(curves, ~ sum(is.finite(.x$value)))
  status <- review$status |>
    dplyr::transmute(series_id = tree_id, package = "treenetproc",
      status = dplyr::if_else(status == "failed", "failed", "ok"),
      n_output = unname(counts[series_id]),
      outcome = dplyr::case_when(status == "failed" ~ "workflow_error",
                                 n_output > 0L ~ "completed", .default = "no_output"),
      step = dplyr::if_else(status == "failed", "03a_ corrections", NA_character_),
      warnings = NA_character_, message)
  names(native) <- stringr::str_c(files$tree_id, "/treenetproc")
  growth <- dplyr::bind_rows(curves)
  list(settings = review$settings, status = status, results = purrr::map(native, ~ list(l2 = .x)),
       growth = growth, comparison = growth, quantities = growth_quantities["treenetproc"])
}

pair_growth_runs <- function(first, second, settings) {
  settings$versions <- c(first$settings$versions, second$settings$versions)
  quantities <- c(first$quantities, second$quantities)
  source_settings <- stats::setNames(list(first$settings, second$settings), names(quantities))
  list(settings = settings, source_settings = source_settings,
       status = dplyr::bind_rows(first$status, second$status),
       results = c(first$results, second$results), quantities = quantities,
       growth = dplyr::bind_rows(first$growth, second$growth),
       comparison = dplyr::bind_rows(first$comparison, second$comparison))
}

# Give the copy its final name once the results and their settings record are complete.
save_comparison_copy <- function(folders, parent_dir, period_label, saved_settings, review, comparison_selection) {
  fs::dir_create(parent_dir)
  pending <- withr::local_tempdir(pattern = ".pending-", tmpdir = parent_dir)
  fs::dir_copy(folders, file.path(pending, basename(folders)))
  # Previous runs may have left a close-up in the output folder. Omit it from this new copy.
  old_close_up <- file.path(pending, "04_growth_comparison", "stem_cycle", "stem_cycle_zoom.png")
  if (file.exists(old_close_up)) fs::file_delete(old_close_up)
  write_comparison_record(file.path(pending, "settings_and_choices"), folders, saved_settings,
                          review, comparison_selection, envir = parent.frame())

  prefix <- if (nzchar(report_prefix)) report_prefix else paste0(fs::path_sanitize(site_id), "_")
  copy_dir <- report_path(period_label, dir = parent_dir, prefix = prefix)
  number <- 1L
  while (file.exists(copy_dir)) {
    number <- number + 1L
    copy_dir <- report_path(paste0(period_label, "_", number), dir = parent_dir, prefix = prefix)
  }
  if (!file.rename(pending, copy_dir)) stop("Could not save comparison copy in ", copy_dir, call. = FALSE)
  copy_dir
}

save_growth_run <- function(run, directory, value_tables = c("growth", "comparison")) {
  dir.create(directory, recursive = TRUE, showWarnings = FALSE)
  saveRDS(run, file.path(directory, "results.rds"))
  readr::write_csv(run$status, file.path(directory, "processing_status.csv"))
  for (name in value_tables) {
    x <- run[[name]]
    if (nrow(x)) x$ts <- format_project_iso8601(x$ts, run$settings$project_tz)
    readr::write_csv(x, file.path(directory, paste0(name, ".csv")))
  }
}

# Keep a missing native result or plotting error visible without losing the other package's plot.
draw_native_plot <- function(title, code, viewport = NULL) {
  tryCatch(force(code), error = function(e) {
    note <- stringr::str_wrap(conditionMessage(e), width = 45)
    message(title, ": ", conditionMessage(e))
    if (is.null(viewport)) {
      graphics::plot.new()
      graphics::title(main = title)
      graphics::text(0.5, 0.5, note)
    } else {
      grid::grid.text(paste(title, note, sep = "\n\n"), vp = viewport)
    }
  })
}

native_plot_result <- function(run, id, package) {
  result <- run$results[[paste(id, package, sep = "/")]]
  if (is.null(result)) {
    status <- dplyr::filter(run$status, series_id == .env$id, package == .env$package)
    stop(paste(c("No saved result.", stats::na.omit(c(status$step, status$message))), collapse = " "),
         call. = FALSE)
  }
  result
}

plot_growth_comparison <- function(run) {
  x <- run$comparison
  tz <- run$settings$project_tz
  bounds <- growth_view_bounds(run$settings)
  midpoint <- bounds[1] + as.numeric(difftime(bounds[2], bounds[1], units = "secs")) / 2
  packages <- sort(unique(run$status$package))
  panels <- run$status |>
    dplyr::mutate(series_id = factor(series_id, levels = run$settings$series_ids),
                  package = factor(package, levels = packages), ts = midpoint, value = NA_real_)
  x$series_id <- factor(x$series_id, levels = run$settings$series_ids)
  x$package <- factor(x$package, levels = packages)
  notes <- dplyr::filter(panels, outcome != "completed")
  notes <- notes |>
    dplyr::mutate(label_y = ifelse(package %in% x$package[is.finite(x$value)], Inf, 0),
                  label = dplyr::case_when(
      outcome == "workflow_blocked" ~ paste("Blocked by pd2env", step, sep = "\n"),
      outcome == "native_error" ~ paste("Native function error", step, sep = "\n"),
      outcome == "no_output" ~ "No relevant native output",
      outcome == "workflow_error" & !is.na(step) ~ paste("Workflow error", step, sep = "\n"),
      TRUE ~ "pd2env workflow error"))
  quantity_labels <- stats::setNames(stringr::str_wrap(unname(run$quantities), width = 22), names(run$quantities))
  # Each treenetproc annual total starts a separate line. GRO keeps its full-history baseline.
  lines <- dplyr::filter(x, kind == "line") |>
    dplyr::mutate(trace = dplyr::if_else(package == "treenetproc" & output == "gro_yr",
                                         format(ts, "%Y", tz = tz), as.character(package)))
  ggplot2::ggplot(panels, ggplot2::aes(ts, value, colour = package)) +
    ggplot2::geom_blank(na.rm = TRUE) +
    ggplot2::geom_line(data = lines, ggplot2::aes(group = trace), linewidth = 0.6, na.rm = TRUE) +
    ggplot2::geom_point(data = dplyr::filter(x, kind == "point"), size = 1.2, na.rm = TRUE) +
    ggplot2::geom_text(data = notes, ggplot2::aes(x = ts, y = label_y, label = label),
                      inherit.aes = FALSE, vjust = 1.4, size = 2.6) +
    ggplot2::facet_grid(package ~ series_id, scales = "free_y", drop = FALSE,
                        labeller = ggplot2::labeller(package = quantity_labels)) +
    ggplot2::scale_x_datetime(timezone = tz, limits = bounds,
                               breaks = scales::breaks_pretty(n = 4), labels = scales::label_date_short(tz = tz),
                               expand = ggplot2::expansion(mult = 0)) +
    ggplot2::labs(x = paste0("Time (", run$settings$project_tz, ")"),
      y = "Native package output (units in row labels)", colour = NULL,
      subtitle = paste(format(bounds, "%Y-%m-%d", tz = tz), collapse = " to "),
      caption = "Panel notes identify unavailable outputs. Full messages and warnings: processing_status.csv.") +
    ggplot2::theme_bw(base_size = 10) + ggplot2::theme(legend.position = "none",
      strip.text.y = ggplot2::element_text(angle = 0), axis.text.x = ggplot2::element_text(size = 7))
}
