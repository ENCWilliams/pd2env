# Inventory only workflow sources, settings and decision records. Keep their original folder names.
comparison_record_files <- function(stage_files, result_folders, deployment_file, correction_file) {
  root <- here::here()
  settings_files <- list.files(here::here("templates"), pattern = "_edit_.*[.]Rmd$")
  sources <- list.files(root, pattern = "^([0-9]{2}[a-z]?_.*[.]Rmd|helpers_.*[.]R)$")
  project_files <- unique(c(sources[!grepl("^[0-9]{2}[a-z]?_edit_", sources)],
                            settings_files, file.path("templates", settings_files), ".Rprofile", "pd2env.Rproj",
                            "renv.lock", "renv/settings.json", "python/combine_amf_dendro.py"))
  review_files <- file.path("01a_resolution_reports",
                            c("approved_reviews.rds", "review_decisions.csv", "review_console_transcript.txt",
                              "review_cases.csv", "stale_reviews.csv", "file_identity_log.csv", "identity_review_evidence.csv",
                              "same_date_resolution_log.csv", "selected_file_copies.csv", "file_provenance_report.md"))
  report_dirs <- c("01b_merge_reports", "01c_eda_plots_reports", "02_package_inputs", "03a_L1_output", "03b_L2_output")
  reports <- purrr::map(report_dirs, function(folder) {
    files <- list.files(here::here(folder), pattern = "[.]csv$", full.names = TRUE)
    as.character(fs::path_rel(files, start = root))
  }) |> unlist(use.names = FALSE)
  stage_records <- unique(c(review_files, reports, unname(stage_files),
                            "01a_same_date_resolved/resolved_file_manifest.csv", "01b_full_series/series_manifest.csv",
                            "01c_precleaned/processing_selection.rds", "01c_precleaned/precleaning_settings.csv",
                            "01c_precleaned/precleaning_status.csv", "01c_precleaned/series_manifest.csv",
                            "01c_precleaned/deployment_manifest.csv", "05_environmental_output/merge_run_metadata.csv"))
  source_dirs <- stats::setNames(result_folders, basename(result_folders))
  record_dirs <- dplyr::coalesce(unname(source_dirs[dirname(stage_records)]), file.path(root, dirname(stage_records)))
  dplyr::bind_rows(
    tibble::tibble(source = file.path(root, project_files), copy = file.path("project_files", project_files)),
    tibble::tibble(source = file.path(record_dirs, basename(stage_records)), copy = file.path("stage_records", stage_records)),
    tibble::tibble(source = c(as.character(deployment_file)[1], as.character(correction_file)[1]),
                   copy = file.path("configured_inputs", c("deployment_metadata.csv", "corrections.csv")))
  ) |>
    dplyr::mutate(available = !is.na(source) & file.exists(source) & !dir.exists(source),
                  modified_utc = format(file.info(source)$mtime, tz = "UTC", usetz = TRUE))
}

# Read the configured values separately from recorded runs, including defaults inherited from the starters.
comparison_configured_settings <- function(envir) {
  config <- new.env(parent = envir)
  config$stage_setting_history <- new.env(parent = emptyenv())
  files <- list.files(here::here("templates"), pattern = "_edit_.*[.]Rmd$")
  purrr::map(files, function(file) {
    tryCatch({
      load_local_settings(envir = config, filename = file)
      dplyr::last(config$stage_setting_history$loads)
    }, error = function(e) setting_rows(file, list(unavailable = conditionMessage(e))))
  }) |> dplyr::bind_rows()
}

# Assemble the private record before giving the comparison copy its final name.
write_comparison_record <- function(directory, result_folders, saved_settings, review, comparison_selection, envir) {
  fs::dir_create(directory)
  stage_files <- c(
    "01a" = "01a_resolution_reports/01a_settings_used.csv", "01b" = "01b_merge_reports/01b_settings_used.csv",
    "01c" = "01c_precleaned/01c_settings_used.csv", "02b" = "02_package_inputs/02b_settings_used.csv",
    "03a_alignment" = "03a_L1_output/03a_alignment_settings_used.csv",
    "03a_cleaning" = "03b_L2_output/03a_cleaning_settings_used.csv",
    "03a_review" = "03b_L2_output/03a_review_settings_used.csv",
    "03a_corrections" = "03c_L2_corrected/03a_corrections_settings_used.csv",
    "03a_export" = "03d_dendro_output/03a_export_settings_used.csv",
    "03a_season" = "03d_dendro_output/03a_season_settings_used.csv",
    "03a_figures" = "03d_dendro_output/03a_figures_settings_used.csv",
    "03b" = "03_dendRoAnalyst_output/03b_settings_used.csv", "03c" = "03_dendrometeR_output/03c_settings_used.csv",
    "05b_optional_merge" = "05_environmental_output/05b_settings_used.csv"
  )
  files <- comparison_record_files(stage_files, result_folders, get("deployment_metadata_file", envir = envir),
                                    get("corrections_csv", envir = envir))
  available <- dplyr::filter(files, available)
  destinations <- file.path(directory, available$copy)
  fs::dir_create(unique(dirname(destinations)))
  fs::file_copy(available$source, destinations)
  readr::write_csv(files, file.path(directory, "files.csv"))

  write_stage_settings(directory, "04", comparison_selection, envir = envir)
  stage_paths <- file.path(directory, "stage_records", stage_files)
  names(stage_paths) <- names(stage_files)
  stage_paths <- c(stage_paths[file.exists(stage_paths)], "04" = file.path(directory, "04_settings_used.csv"))
  stage_values <- purrr::map(stage_paths, readr::read_csv, col_types = readr::cols(.default = "c")) |>
    dplyr::bind_rows(.id = "stage")
  batch_values <- purrr::imap(saved_settings, ~ setting_rows(.y, .x)) |> dplyr::bind_rows(.id = "stage")
  exports <- c("01c_precleaned/precleaning_settings.csv", "02_package_inputs/input_settings.csv")
  checkpoint_values <- purrr::map(exports, function(file) {
    path <- file.path(directory, "stage_records", file)
    if (file.exists(path)) setting_rows(file, readr::read_csv(path, col_types = readr::cols(.default = "c")))
  }) |> dplyr::bind_rows()
  settings <- dplyr::bind_rows(list(
    "Saved comparison inputs" = batch_values, "Checkpoint or export on disk" = checkpoint_values, "Recorded by stage" = stage_values,
    "Configured when copied" = comparison_configured_settings(envir)
  ), .id = "record")
  readr::write_csv(settings, file.path(directory, "settings.csv"))

  if (!is.null(review$corrections)) readr::write_csv(review$corrections, file.path(directory, "reviewed_corrections.csv"))
  writeLines(c(
    paste("Comparison record saved", format(Sys.time(), tz = "UTC", usetz = TRUE)),
    "In settings.csv, Saved comparison inputs comes from the package batches read by Stage 04. Recorded by stage shows the latest available stage records, their setting loads in order, values at output and labeled package defaults. Configured when copied shows the configuration on disk.",
    "files.csv lists the source paths, original modification times, archive paths and availability. Older runs can have settings that were never recorded. Dated reports can cover more than one run.",
    "For identity decisions and reasons, open stage_records/01a_resolution_reports/review_decisions.csv and review_console_transcript.txt in the same folder. The other stage_records folders hold file selections, reconciliation and QC records, checkpoint metadata and package input choices. Any 05b records belong to the optional environmental merge.",
    "project_files contains the private settings notebooks, starter defaults, workflow code and package lockfile at copy time. configured_inputs holds the deployment and correction files as they stood when copied.",
    if (is.null(review$corrections)) "This reviewed batch did not store its correction registry. See the archived correction outcomes and the separately labeled configured copy." else "reviewed_corrections.csv contains the registry rows submitted for this reviewed batch, including reasons. Check corrections_status in the reviewed outputs for per-series outcomes."
  ), file.path(directory, "README.txt"))
}
