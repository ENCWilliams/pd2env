library(tidyverse)
library(lubridate)
library(data.table)
source("helpers_raw_data.R")
source("helpers_time_alignment.R")
source("helpers_raw_completeness.R")
source("helpers_precleaning.R")

read_chunk <- function(path, label) {
  lines <- readLines(path, warn = FALSE)
  start <- which(startsWith(lines, paste0("```{r ", label))) + 1L
  end <- which(seq_along(lines) > start & lines == "```")[1L] - 1L
  parse(text = lines[start:end])
}
eval(read_chunk("02_format_package_inputs.Rmd", "package-format-functions"))

check_formats <- function() {
  work <- tempfile("precleaning-")
  dir.create(work)
  on.exit(unlink(work, recursive = TRUE), add = TRUE)
  file <- file.path(work, "series_1001t_full_series.csv")
  writeLines(c(
    "0;2025.06.01 07:45;-32;10;-200;-200;100;206;0",
    "1;2025.06.01 08:00;-32;NA;-200;-200;0;206;0",
    "2;2025.06.01 08:15;-32;12;-200;-200;102;206;1",
    "3;2025.06.01 08:30;-32;13;-200;-200;103;206;34",
    "4;2025.06.01 08:45;-32;14;-200;-200;NA;206;151",
    "5;2025.06.01 09:00;-32;NA;-200;-200;105;206;0",
    "6;2025.06.01 09:15;-32;NA;-200;-200;NA;206;0",
    "7;2025.06.01 07:45;-32;99;-200;-200;999;206;1"
  ), file)
  identity <- tibble(series_id = "1001t", site_id = "synthetic", tree_id = "1001", organ = "trunk")
  tz <- "Etc/GMT+8"
  flags <- c(0, 34, 151)
  interval <- 15

  for (drop_zeros in c(FALSE, TRUE)) {
    result <- preclean_series_file(file, identity, tz, flags, drop_zeros)
    if (result$status$status != "ok") stop(result$status$message)
    # Compare with the original L0 assembly.
    raw <- read_raw_file(file) %>% filter(errflag %in% flags)
    old <- data.frame(
      ts = format(with_tz(raw$ts, tz), "%Y-%m-%d %H:%M:%S"),
      `1001t` = as.numeric(raw$value), `1001t_temp` = as.numeric(raw$t1),
      check.names = FALSE
    )
    if (drop_zeros) old$`1001t`[old$`1001t` == 0 & !is.na(old$`1001t`)] <- NA_real_
    old <- old[!(is.na(old$`1001t`) & is.na(old$`1001t_temp`)), ]
    rownames(old) <- NULL

    formatted <- format_package_inputs(result$data, tz, expected_interval_minutes = interval)
    grid <- format(seq(min(result$data$ts), max(result$data$ts), by = interval * 60),
                   tz = tz, format = "%Y-%m-%d %H:%M:%S")
    grid_values <- old$`1001t`[match(grid, old$ts)]
    stopifnot(
      identical(formatted$treenetproc$`1001t`, old),
      result$status$rows_raw == 7L,
      result$status$rows_flag_excluded == 1L,
      result$status$zero_values_replaced == as.integer(drop_zeros),
      result$status$status == "ok",
      formatted$treenetproc$`1001t`$ts[1] == "2025-05-31 23:45:00",
      inherits(formatted$dendroanalyst$Time, "POSIXct"),
      identical(formatted$dendroanalyst$`1001t`, old$`1001t` / 1000),
      identical(rownames(formatted$dendrometer), grid),
      identical(formatted$dendrometer$`1001t`, grid_values),
      is.na(formatted$dendrometer["2025-06-01 00:15:00", "1001t"])
    )
    selected <- format_package_inputs(result$data, tz, "treenetproc")
    stopifnot(identical(names(selected), "treenetproc"),
              identical(selected$treenetproc, formatted$treenetproc))
    if (!drop_zeros) {
      stopifnot("2025-06-01 00:00:00" %in% old$ts)
      settings <- precleaning_settings("synthetic", tz, flags, FALSE)
      saveRDS(result$data, file.path(work, "precleaned_data.rds"))
      write_csv(settings, file.path(work, "precleaning_settings.csv"))
      stopifnot(identical(read_precleaned_checkpoint(work, settings), result$data))
      changed <- precleaning_settings("synthetic", tz, flags, TRUE)
      stopifnot(inherits(try(read_precleaned_checkpoint(work, changed), silent = TRUE), "try-error"))

      # Execute the actual export chunk in a temporary directory, then its consumer.
      env <- new.env()
      env$site_id <- "synthetic"
      env$project_tz <- tz
      env$errflag_keep <- flags
      env$drop_zero_values <- FALSE
      env$precleaned_dir <- file.path(work, "01c_precleaned")
      env$package_input_dir <- file.path(work, "02_package_inputs")
      env$package_outputs <- c("treenetproc", "dendRoAnalyst", "dendrometeR")
      env$process_series <- NULL
      env$process_period <- NULL
      env$expected_raw_sampling_interval_minutes <- interval
      env$l1_dir <- file.path(work, "03a_L1_output")
      env$series_manifest <- mutate(identity, file = basename(file))
      env$is_excluded <- FALSE
      env$full_series_dir <- work
      env$deployments <- identity
      eval(read_chunk("01c_qaqc_precleaning.Rmd", "save-precleaned-checkpoint"), envir = env)
      eval(read_chunk("02_format_package_inputs.Rmd", "save-package-inputs"), envir = env)
      eval(read_chunk("03a_treenetproc_L1.Rmd", "setup-directories-define-names"), envir = env)
      stopifnot(identical(env$l0_data$`1001t`, old))
      settings_path <- file.path(env$precleaned_dir, "precleaning_settings.csv")
      write_csv(changed, settings_path)
      stale_settings <- try(eval(read_chunk("03a_treenetproc_L1.Rmd", "setup-directories-define-names"),
                                 envir = env), silent = TRUE)
      stopifnot(inherits(stale_settings, "try-error"))
      write_csv(settings, settings_path)
      from_csv <- read.csv(
        file.path(env$package_input_dir, "dendrometeR", "inputs.csv"),
        row.names = 1, check.names = FALSE
      )
      from_rds <- readRDS(file.path(env$package_input_dir, "dendrometeR", "inputs.rds"))
      exported_settings <- read_csv(file.path(env$package_input_dir, "input_settings.csv"),
                                    show_col_types = FALSE)
      stopifnot(identical(rownames(from_csv), grid),
                identical(as.numeric(from_csv$`1001t`), grid_values),
                identical(from_rds, formatted$dendrometer),
                exported_settings$dendrometer_interval_minutes == interval)
      saveRDS(empty_precleaned_data(tz),
              file.path(env$precleaned_dir, "precleaned_data.rds"))
      stale <- try(eval(read_chunk("03a_treenetproc_L1.Rmd", "setup-directories-define-names"),
                        envir = env), silent = TRUE)
      stopifnot(inherits(stale, "try-error"))

      other <- result$data %>% filter(row_number() == 1L) %>%
        mutate(series_id = "1002b", tree_id = "1002", organ = "branch", value = 200)
      multiple <- format_package_inputs(bind_rows(result$data, other), tz,
                                        expected_interval_minutes = interval)
      stopifnot(nrow(multiple$treenetproc$`1002b`) == 1L,
                is.na(multiple$dendroanalyst$`1002b`[2]),
                multiple$dendrometer$`1002b`[1] == 200)
      # The configured cadence controls inserted rows; other exports remain observed-only.
      sparse <- result$data %>% slice(1L, n()) %>%
        mutate(ts = ts[1L] + c(0, 2 * 3600))
      hourly <- format_package_inputs(sparse, tz, expected_interval_minutes = 60)
      stopifnot(nrow(hourly$dendrometer) == 3L,
                all(diff(as.numeric(as.POSIXct(rownames(hourly$dendrometer), tz = tz))) == 3600),
                is.na(hourly$dendrometer$`1001t`[2]),
                nrow(hourly$dendroanalyst) == 2L,
                identical(hourly$dendroanalyst$Time, sparse$ts),
                identical(hourly$treenetproc$`1001t`$`1001t`, sparse$value))
      off_grid <- sparse %>% mutate(ts = replace(ts, 2L, ts[2L] + 60))
      rejected <- try(format_package_inputs(off_grid, tz, "dendrometeR", interval),
                      silent = TRUE)
      stopifnot(inherits(rejected, "try-error"),
                grepl("No timestamps were rounded or dropped", as.character(rejected)),
                nrow(format_package_inputs(off_grid, tz, "dendRoAnalyst")$dendroanalyst) == 2L)
    }
  }
  empty <- preclean_series_file(file, identity, tz, numeric())
  stopifnot(nrow(empty$data) == 0L, empty$status$status == "empty")
  failed <- suppressWarnings(preclean_series_file(file.path(work, "absent.csv"), identity, tz, flags))
  stopifnot(failed$status$status == "failed", nrow(failed$data) == 0L)
}
check_formats()
cat("Shared precleaning and package-format checks passed.\n")
