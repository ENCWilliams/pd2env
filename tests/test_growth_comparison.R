# Run from the project root with all three optional packages available.
suppressPackageStartupMessages(library(tidyverse))

read_growth_chunk <- function(path, label) {
  lines <- readLines(path, warn = FALSE)
  first <- which(startsWith(lines, paste0("```{r ", label))) + 1L
  last <- which(seq_along(lines) > first & lines == "```")[1L] - 1L
  parse(text = lines[first:last])
}

check_growth_comparison <- function() {
  work <- tempfile("growth-comparison-")
  dir.create(work)
  env <- new.env(parent = globalenv())
  for (file in c("helpers_setup.R", "helpers_time_alignment.R", "helpers_raw_completeness.R", "helpers_precleaning.R",
                 "helpers_growth_processing.R")) source(file, local = env)
  env$source_rmd_chunks("04_compare_growth.Rmd", envir = env, chunks = "native-commands")
  env$site_id <- "synthetic"
  env$project_tz <- "Etc/GMT+8"
  env$errflag_keep <- c(0, 34, 151)
  env$drop_zero_values <- FALSE
  env$expected_raw_sampling_interval_minutes <- 15
  env$reso <- 30
  env$tol_out <- 10
  env$tol_jump <- 50
  env$lowtemp <- 5
  env$frost_thr <- 5
  env$interpol <- 0
  env$process_series <- NULL
  env$fill_package_gaps <- FALSE
  env$package_outputs <- c("treenetproc", "dendrometeR", "dendRoAnalyst")
  env$precleaned_dir <- file.path(work, "checkpoint")
  env$package_input_dir <- file.path(work, "package_inputs")
  dir.create(env$precleaned_dir)
  dir.create(env$package_input_dir)
  ts <- seq(as.POSIXct("2001-05-01", tz = env$project_tz), by = "15 min", length.out = 96 * 10)
  x <- seq_along(ts)
  data <- bind_rows(lapply(1:2, function(tree) {
    tibble(series_id = paste0(1000 + tree, "t"), site_id = "synthetic",
      tree_id = as.character(1000 + tree), organ = "trunk", ts = ts,
      value = 100 + tree * 10 + round(20 * sin(2 * pi * x / 96) + x * tree * 0.02, 1),
      temperature = 12 + round(2 * sin(2 * pi * x / 96), 1), errflag = 0)
  }))
  env$process_period <- format(range(ts), tz = env$project_tz, format = "%Y-%m-%d %H:%M:%S")
  write_csv(env$precleaning_settings(env$site_id, env$project_tz, env$errflag_keep, FALSE),
            file.path(env$precleaned_dir, "precleaning_settings.csv"))
  manifest <- distinct(data, series_id, site_id, tree_id, organ)
  write_csv(manifest, file.path(env$precleaned_dir, "series_manifest.csv"))
  write_csv(manifest, file.path(env$precleaned_dir, "deployment_manifest.csv"))
  write_csv(mutate(manifest, status = "ok"), file.path(env$precleaned_dir, "precleaning_status.csv"))
  export <- function(data) {
    saveRDS(data, file.path(env$precleaned_dir, "precleaned_data.rds"))
    eval(read_growth_chunk("02_format_package_inputs.Rmd", "save-package-inputs"), env)
  }
  eval(read_growth_chunk("02_format_package_inputs.Rmd", "package-format-functions"), env)
  export(data)
  previous_tz <- Sys.getenv("tz", unset = NA_character_)
  run <- env$run_growth_tracks(env$zero_growth_processors)
  stem <- env$run_growth_tracks(env$stem_cycle_processors)
  stopifnot(identical(Sys.getenv("tz", unset = NA_character_), previous_tz),
    nrow(run$status) == 4L, all(run$status$status == "ok"),
    nrow(stem$status) == 4L, all(stem$status$status == "ok"),
    n_distinct(run$comparison$series_id) == 2L, n_distinct(run$comparison$package) == 2L,
    n_distinct(stem$comparison$series_id) == 2L, n_distinct(stem$comparison$package) == 2L)
  for (id in manifest$series_id) {
    analyst <- run$results[[paste(id, "dendRoAnalyst", sep = "/")]]
    expected <- analyst$phases$ZG_phase$GRO
    actual <- filter(run$growth, series_id == id, package == "dendRoAnalyst")$value
    stopifnot(isTRUE(all.equal(actual, expected)),
      identical(as.numeric(analyst$prepared$data$TIME), as.numeric(ts)),
      isTRUE(all.equal(analyst$observed[[id]], filter(data, series_id == id)$value / 1000)))
    treenet <- run$results[[paste(id, "treenetproc", sep = "/")]]
    analyst_stem <- stem$results[[paste(id, "dendRoAnalyst", sep = "/")]]
    increments <- filter(analyst_stem$phases$SC_cycle, Phases == 3)
    stem_values <- filter(stem$growth, series_id == id, package == "dendRoAnalyst")
    dendrometer <- stem$results[[paste(id, "dendrometeR", sep = "/")]]
    stopifnot(identical(filter(run$growth, series_id == id, package == "treenetproc")$value, treenet$l2$gro_yr),
      identical(stem_values$value, increments$Magnitude),
      identical(stem_values$ts, increments$End),
      all(stem_values$unit == "mm" & stem_values$kind == "point"),
      identical(filter(stem$growth, series_id == id, package == "dendrometeR")$value,
                filter(dendrometer$statistics$cycleStats, phase == 3)$magnitude))
  }
  env$save_growth_run(run, file.path(work, "result"))
  env$save_growth_run(stem, file.path(work, "stem_result"))
  csv <- read_csv(file.path(work, "result", "comparison.csv"),
                  col_types = cols(ts = col_character()))
  stopifnot(all(grepl("-08:00$", csv$ts)))
  plot_path <- getOption("pd2env.smoke_plot_path", file.path(work, "comparison.png"))
  ggsave(plot_path, env$plot_growth_comparison(run), width = 11, height = 5.5, dpi = 120)
  ggsave(file.path(work, "stem_cycle.png"), env$plot_growth_comparison(stem),
         width = 11, height = 5.5, dpi = 120)

  # Raw timestamp gaps block the phase methods until filling is explicitly enabled.
  gapped <- filter(data, !(series_id == "1001t" & ts %in% ts[300:302]))
  export(gapped)
  blocked <- env$run_growth_tracks(env$stem_cycle_processors, series_ids = "1001t")
  stopifnot(all(blocked$status$status == "failed"), nrow(blocked$comparison) == 0)
  filled <- env$run_growth_tracks(env$zero_growth_processors["dendroanalyst"], series_ids = "1001t", fill_gaps = TRUE)
  stopifnot(all(filled$status$status == "ok"))
  export(data)
  write("", file.path(env$precleaned_dir, "precleaning_settings.csv"), append = TRUE)
  stale <- try(env$run_growth_tracks(env$zero_growth_processors), silent = TRUE)
  stopifnot(inherits(stale, "try-error"))
  cat("Synthetic 02_ handoff, zero-growth/stem-cycle pairs, two-tree native outputs, timezone, plots, gap opt-in, and stale-input checks passed.\n")
}

check_growth_comparison()
