# Load matching native records for the overview and treenetproc diagnostics.
read_dendro_review <- function(id, l1_dir, l2_dir) {
  l1_path <- file.path(l1_dir, paste0(id, "_L1.rds"))
  l2_path <- file.path(l2_dir, paste0(id, "_L2.rds"))
  if (!file.exists(l1_path)) stop("No saved L1 for ", id, ". Run alignment first.")
  if (!file.exists(l2_path)) stop("No saved L2 for ", id, ". Run proc-l2 first.")
  if (file.mtime(l1_path) > file.mtime(l2_path)) {
    warning("L1 is newer than saved L2 for ", id, ". Reprocess if L1 changed.")
  }

  l1 <- read_stage_rds(l1_path) |> dplyr::filter(series == id)
  l2 <- read_stage_rds(l2_path)
  if (!identical(unique(as.character(l2$series)), as.character(id)) ||
      !identical(l1$ts, l2$ts) || is.unsorted(l2$ts) || anyDuplicated(l2$ts)) {
    stop("Expected matching, ordered L1 and L2 timestamps for ", id, ". Check the saved stages.")
  }
  list(l1 = l1, l2 = l2, readings = tibble::tibble(
    ts = l2$ts, aligned = l1$value, cleaned = l2$value, flags = l2$flags
  ))
}

# Plot the saved values on their original scale. Ticks also mark flags on missing readings.
plot_l2_overview <- function(readings, title, tz) {
  if (!nrow(readings)) stop("No saved readings for ", title, ". Check the review period.")
  ggplot(readings, aes(x = ts)) +
    geom_line(aes(y = aligned, colour = "Aligned (L1)"), linewidth = 0.7, na.rm = TRUE) +
    geom_line(aes(y = cleaned, colour = "Cleaned (L2)"), linewidth = 0.4, na.rm = TRUE) +
    geom_rug(data = dplyr::filter(readings, !is.na(flags), flags != ""),
             sides = "b", colour = "#B3261E", linewidth = 0.35) +
    scale_colour_manual(values = c("Aligned (L1)" = "grey55", "Cleaned (L2)" = "#0072B2"),
                        name = NULL) +
    scale_x_datetime(timezone = tz) +
    labs(title = title, x = paste("Time in", tz), y = "Displacement (µm)",
         caption = "Red ticks mark automatic cleaning actions recorded by treenetproc.") +
    theme_paper() + theme(legend.position = "top")
}
