# Shared setup loading, local settings, saved-stage checks, and output naming.

# Evaluate all chunks in order, or only the requested chunk names.
source_rmd_chunks <- function(rmd_path, envir = parent.frame(), chunks = NULL) {
  lines <- readLines(rmd_path)
  in_chunk <- FALSE
  include_chunk <- FALSE
  code_lines <- character(0)
  for (line in lines) {
    if (!in_chunk && grepl("^```\\{r", line)) {
      in_chunk <- TRUE
      label <- sub("^```\\{r\\s*([^, }]*).*", "\\1", line)
      include_chunk <- is.null(chunks) || label %in% chunks
      next
    }
    if (in_chunk && grepl("^```\\s*$", line)) { in_chunk <- FALSE; next }
    if (in_chunk && include_chunk) code_lines <- c(code_lines, line)
  }
  eval(parse(text = code_lines), envir = envir)
}

# Read starter defaults and private settings, optionally copying only selected values.
load_local_settings <- function(settings = NULL, envir = parent.frame(),
                                filename = "00a_edit_site_settings.Rmd") {
  path <- here::here(filename)
  if (!file.exists(path)) {
    stop("Open pd2env.Rproj in a fresh R session to create ", filename, ", then edit its settings.")
  }
  local_settings <- new.env(parent = envir)
  source_rmd_chunks(here::here("templates", filename),
                    envir = local_settings)
  history <- get0("stage_setting_history", envir = envir)
  # Older private files kept reso in 00a. An explicit 02c choice takes precedence.
  if (filename == "02c_edit_package_settings.Rmd" && !is.null(history$legacy_site_reso)) {
    local_settings$reso <- history$legacy_site_reso
  }
  source_rmd_chunks(path, envir = local_settings)
  values <- as.list(local_settings)
  if (!is.null(settings)) {
    values <- values[intersect(settings, names(values))]
  }
  if (!is.null(history)) {
    if (filename == "00a_edit_site_settings.Rmd") history$legacy_site_reso <- local_settings$reso
    history$loads <- append(history$loads, list(setting_rows(filename, values)))
  }
  list2env(values, envir = envir)
  invisible(NULL)
}

# Keep named vectors, empty selections and NULL distinguishable in the human-readable record.
setting_rows <- function(source, values) {
  tibble::tibble(source = source, setting = names(values),
                 value = purrr::map_chr(values, function(x) {
                   if (inherits(x, "Date") || inherits(x, "POSIXt")) x <- as.character(x)
                   deparse1(x, width.cutoff = 500L)
                 }))
}

# Save the settings actually loaded in this session, including later chunk-specific reloads.
write_stage_settings <- function(directory, stage, resolved = list(), methods = list(), envir = parent.frame()) {
  history <- get("stage_setting_history", envir = envir, inherits = TRUE)
  loaded_names <- unlist(purrr::map(history$loads, "setting"), use.names = FALSE)
  setting_names <- unique(c(loaded_names, "project_utc_offset_minutes", "logger_tz_code"))
  present <- vapply(setting_names, exists, logical(1), envir = envir, inherits = TRUE)
  effective <- mget(setting_names[present], envir = envir, inherits = TRUE)
  effective[names(resolved)] <- resolved
  records <- c(history$loads, list(setting_rows("Values at stage output", effective)))
  defaults <- purrr::imap(methods, function(fun, name) {
    arguments <- as.list(formals(fun))
    supplied_only <- vapply(arguments, identical, logical(1), quote(expr = ))
    setting_rows(paste("Package defaults for", name), arguments[!supplied_only])
  })
  records <- c(records, unname(defaults))
  rows <- dplyr::bind_rows(records, .id = "load_order")
  readr::write_csv(rows, file.path(directory, paste0(stage, "_settings_used.csv")))
}

# Reject saved treenetproc data with a different timezone or cadence.
read_stage_rds <- function(path, reso) {
  x <- readRDS(path)
  if (!("ts" %in% names(x))) {
    stop("read_stage_rds(): no 'ts' column in ", basename(path))
  }
  tzone <- attr(x$ts, "tzone")
  if (is.null(tzone) || !nzchar(tzone[1]) || !identical(tzone[1], project_tz)) {
    stop("read_stage_rds(): ", basename(path), " has ts tzone '",
         if (is.null(tzone)) "<none>" else tzone[1],
         "', expected '", project_tz, "'. Re-run 03a_ rather than passing this on.")
  }
  validate_stage_cadence(x, reso)
  x
}

# Default to the caller's output directory; 00a_ supplies the naming settings.
report_path <- function(filename, dir = NULL, prefix = report_prefix) {
  if (is.null(dir)) dir <- get0("out_dir", envir = parent.frame(), inherits = TRUE)
  if (is.null(dir)) {
    stop("report_path(): no 'dir' supplied and no 'out_dir' found in scope.")
  }

  ext  <- tools::file_ext(filename)
  base <- tools::file_path_sans_ext(filename)
  if (add_date_suffix) base <- paste0(base, "_", format(Sys.Date(), "%Y%m%d"))

  if (nzchar(ext)) base <- paste0(base, ".", ext)
  file.path(dir, paste0(prefix, base))
}
