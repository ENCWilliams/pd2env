source("helpers_setup.R")

check_setup_loading <- function() {
  path <- tempfile(fileext = ".Rmd")
  on.exit(unlink(path), add = TRUE)
  writeLines(c(
    "Prose is not R code.",
    "```{r first}",
    "setup_value <- 2L",
    "```",
    "```{python}",
    "This is not R either.",
    "```",
    "```{r second, eval=FALSE}",
    "setup_value <- setup_value + 3L",
    "```"
  ), path)

  # The existing loader evaluates all R chunks, including ones marked eval=FALSE.
  target <- new.env(parent = globalenv())
  source_rmd_chunks(path, envir = target)
  stopifnot(identical(target$setup_value, 5L),
            !exists("setup_value", envir = globalenv(), inherits = FALSE))
  selected <- new.env(parent = globalenv())
  source_rmd_chunks(path, envir = selected, chunks = "first")
  stopifnot(identical(selected$setup_value, 2L))
  caller <- function() {
    source_rmd_chunks(path)
    setup_value
  }
  stopifnot(identical(caller(), 5L))

  source_rmd_chunks("00b_load_and_check_settings.Rmd", envir = target, chunks = "setup")
  source_rmd_chunks("templates/00a_edit_settings.Rmd", envir = target)
  source_rmd_chunks("00b_load_and_check_settings.Rmd", envir = target,
                    chunks = c("validate-project-settings", "deployment-metadata"))
  expected <- list(tol_jump = 50, tol_out = 10, lowtemp = 5, frost_thr = 5,
                   interpol = 0, grow_seas_tol = 0.20)
  unset <- c("site_id", "raw_dendro_dir", "deployment_metadata_file",
             "fluxnet_input_file", "deployments", "review_tree", "review_year",
             "plot_years", "process_period", "process_series")
  stopifnot(identical(mget(names(expected), envir = target), expected),
            all(vapply(mget(unset, envir = target), is.null, logical(1))),
            identical(target$project_tz, "UTC"),
            target$project_utc_offset_minutes == 0L,
            length(target$series_to_exclude) == 0L,
            length(target$review_months) == 0L,
            target$reso == 30,
            identical(target$errflag_keep, c(0, 34, 151)),
            identical(target$drop_zero_values, FALSE),
            !exists("read_stage_rds", envir = target, inherits = FALSE))

  # Settings remain user-adjustable in 00a_, without setup declaring them again.
  setup <- readLines("templates/00a_edit_settings.Rmd", warn = FALSE)
  setup <- sub("tol_jump  <- 50", "tol_jump  <- 75", setup, fixed = TRUE)
  writeLines(setup, path)
  source_rmd_chunks(path, envir = target)
  stopifnot(target$tol_jump == 75)
}

check_output_naming <- function() {
  env <- new.env(parent = globalenv())
  sys.source("helpers_setup.R", envir = env)
  env$report_prefix <- "synthetic_"
  env$add_date_suffix <- FALSE
  stopifnot(identical(env$report_path("report.csv", dir = "output"),
                      file.path("output", "synthetic_report.csv")))
  env$add_date_suffix <- TRUE
  stopifnot(identical(env$report_path("report.csv", dir = "output"),
    file.path("output", paste0("synthetic_report_", format(Sys.Date(), "%Y%m%d"), ".csv"))))
  caller <- function() {
    out_dir <- "caller-output"
    env$report_path("report.csv")
  }
  stopifnot(identical(caller(), env$report_path("report.csv", dir = "caller-output")))
}

check_setup_loading()
check_output_naming()
cat("Shared setup loading, defaults, and output naming checks passed.\n")
