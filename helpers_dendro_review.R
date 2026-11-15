# Select native review pages from the full record so correction IDs stay consistent.

read_dendro_review <- function(id, l1_dir, l2_dir) {
  l1_path <- file.path(l1_dir, paste0(id, "_L1.rds"))
  l2_path <- file.path(l2_dir, paste0(id, "_L2.rds"))
  if (!file.exists(l1_path)) stop("No saved L1 for ", id, ". Run 03a_ first.")
  if (!file.exists(l2_path)) {
    stop("No saved L2 for ", id, ". Run rebuild_l2() in the optional proc-l2 chunk first.")
  }
  if (file.mtime(l1_path) > file.mtime(l2_path)) {
    warning("L1 is newer than saved L2 for ", id,
            ". Reprocess if the L1 data changed; review uses saved L2.")
  }
  list(l1 = read_stage_rds(l1_path), l2 = read_stage_rds(l2_path))
}

plot_dendro_review <- function(dendro_l1, dendro_l2, year = NULL, months = NULL,
                              tz = "UTC", export_dir = NULL) {
  if (!is.null(year) && (length(year) != 1L || !is.numeric(year) || is.na(year) ||
      !is.finite(year) || year != as.integer(year))) {
    stop("review_year must be one whole calendar year.")
  }
  if (is.null(year) && !is.null(months)) stop("Choose a year before selecting months.")
  if (!is.null(months) && (!is.numeric(months) || anyNA(months) ||
      any(!is.finite(months) | months < 1 | months > 12 | months != trunc(months)))) {
    stop("review_months must contain month numbers from 1 to 12.")
  }
  if (!is.null(months) && length(months) == 0L) return(invisible(character()))
  ids <- unique(dendro_l2$series)
  if (length(ids) != 1L) stop("Review one tree at a time.")
  dendro_l1 <- dendro_l1[dendro_l1$series == ids, ] # temperature is not plotted
  if (!identical(dendro_l1$ts, dendro_l2$ts)) {
    stop("Saved L1 and L2 timestamps differ for ", ids,
         ". Run rebuild_l2() in the optional proc-l2 chunk, then review again.")
  }
  if (is.unsorted(dendro_l2$ts) || anyDuplicated(dendro_l2$ts)) {
    stop("Review inputs must have unique timestamps in chronological order.")
  }

  period <- if (is.null(year)) "full" else if (is.null(months)) "yearly" else "monthly"
  fmt <- if (is.null(months)) "%Y" else "%Y-%m"
  labels <- if (is.null(year)) rep("full", nrow(dendro_l2)) else
    format(dendro_l2$ts, fmt, tz = tz)
  # Native output has one page per period with data, then a growth summary.
  periods <- unique(labels)
  periods <- periods[vapply(periods, function(label) {
    rows <- labels == label
    any(!is.na(dendro_l1$value[rows])) && any(!is.na(dendro_l2$value[rows]))
  }, logical(1))]
  wanted <- if (is.null(year)) "full" else if (is.null(months)) as.character(year) else
    sprintf("%d-%02d", as.integer(year), sort(unique(as.integer(months))))
  absent <- setdiff(wanted, periods)
  if (length(absent)) {
    stop("No native review page with both L1 and L2 data for: ",
         paste(absent, collapse = ", "), ". Available: ", paste(periods, collapse = ", "))
  }

  old_warn <- getOption("warn") # native plotting changes this global option
  on.exit(options(warn = old_warn), add = TRUE)
  captured <- evaluate::evaluate(
    "treenetproc::plot_proc_L2(dendro_L1 = dendro_l1, dendro_L2 = dendro_l2,
       plot_period = period, plot_show = 'all', plot_export = FALSE, tz = tz)",
    envir = environment(), new_device = TRUE, stop_on_error = 2,
    keep_message = FALSE
  )
  for (item in captured) if (inherits(item, "warning")) warning(conditionMessage(item))
  pages <- Filter(function(item) inherits(item, "recordedplot"), captured)
  if (length(pages) != length(periods) + 1L) {
    stop("Native plot layout changed: expected ", length(periods) + 1L,
         " pages, received ", length(pages), ". No selected pages were displayed.")
  }
  selected <- match(wanted, periods)
  if (!is.null(export_dir)) dir.create(export_dir, recursive = TRUE, showWarnings = FALSE)
  for (i in selected) {
    if (!is.null(export_dir)) {
      save_page <- function() {
        path <- file.path(export_dir, paste0(ids, "_L2_review_", periods[i], ".png"))
        grDevices::png(path, width = 11, height = 10, units = "in", res = 150)
        on.exit(grDevices::dev.off(), add = TRUE)
        grDevices::replayPlot(pages[[i]])
      }
      save_page()
    }
    # Start a page for knitr. Interactive replay opens the page itself.
    if (isTRUE(getOption("knitr.in.progress"))) graphics::plot.new()
    grDevices::replayPlot(pages[[i]])
  }
  invisible(wanted)
}
