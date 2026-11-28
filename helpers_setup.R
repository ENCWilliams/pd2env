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
  source_rmd_chunks(path, envir = local_settings)
  values <- as.list(local_settings)
  if (!is.null(settings)) {
    values <- values[intersect(settings, names(values))]
  }
  list2env(values, envir = envir)
  invisible(NULL)
}

# Reject saved treenetproc data with a different timezone or cadence.
read_stage_rds <- function(path) {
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
report_path <- function(filename, dir = NULL) {
  if (is.null(dir)) dir <- get0("out_dir", envir = parent.frame(), inherits = TRUE)
  if (is.null(dir)) {
    stop("report_path(): no 'dir' supplied and no 'out_dir' found in scope.")
  }

  ext  <- tools::file_ext(filename)
  base <- tools::file_path_sans_ext(filename)
  if (add_date_suffix) base <- paste0(base, "_", format(Sys.Date(), "%Y%m%d"))

  file.path(dir, paste0(report_prefix, base, ".", ext))
}
