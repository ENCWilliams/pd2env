# Load matching native records for the overview and treenetproc diagnostics.
read_dendro_review <- function(id, l1_dir, l2_dir, reso) {
  l1_path <- file.path(l1_dir, paste0(id, "_L1.rds"))
  l2_path <- file.path(l2_dir, paste0(id, "_L2.rds"))
  if (!file.exists(l1_path)) stop("No saved L1 for ", id, ". Run alignment first.")
  if (!file.exists(l2_path)) stop("No saved L2 for ", id, ". Run proc-l2 first.")
  if (file.mtime(l1_path) > file.mtime(l2_path)) {
    warning("L1 is newer than saved L2 for ", id, ". Reprocess if L1 changed.")
  }

  l1 <- read_stage_rds(l1_path, reso) |> dplyr::filter(series == id)
  l2 <- read_stage_rds(l2_path, reso)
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

# The reviewed history uses native L2 values at their recorded times.
plot_reviewed_history <- function(l2, id, tz) {
  panels <- c(value = "Displacement", max = "Displacement",
              gro_yr = "Annual growth", twd = "Tree water deficit")
  history <- l2 |>
    dplyr::filter(series == id) |>
    dplyr::select(ts, value, max, gro_yr, twd) |>
    tidyr::pivot_longer(-ts, names_to = "field", values_to = "reading") |>
    dplyr::mutate(panel = factor(panels[field], levels = unique(panels)),
                  trace = dplyr::if_else(field == "gro_yr", paste(field, format(ts, "%Y", tz = tz)), field))
  span <- lubridate::with_tz(range(history$ts), tz)
  new_years <- seq(lubridate::floor_date(span[1], "year"), span[2], by = "year")
  ggplot(history, aes(ts, reading, colour = field, group = trace)) +
    geom_vline(xintercept = new_years[new_years > span[1]], colour = "grey65", linetype = "dashed") +
    geom_line(linewidth = 0.45, na.rm = TRUE) +
    facet_wrap(vars(panel), ncol = 1, scales = "free_y") +
    scale_colour_manual(values = c(value = "#21618C", max = "#C35819", gro_yr = "#276749", twd = "#614478"),
                        breaks = c("value", "max"), labels = c("Cleaned displacement", "Running maximum"),
                        name = NULL) +
    scale_x_datetime(timezone = tz, breaks = scales::breaks_pretty(n = 7),
                     labels = scales::label_date_short(tz = tz), expand = expansion(mult = 0)) +
    labs(title = paste("Reviewed treenetproc history for", id), x = paste("Time in", tz),
         y = "Micrometers", caption = "Dashed lines mark January 1. Each panel has its own vertical scale.") +
    theme_paper() + theme(legend.position = "top")
}
