# Shared fonts, palettes, scales, and report styling for 01c_ and 03d_.

library(ggplot2)
library(dplyr)
library(scico)
library(systemfonts)
library(ragg)
# Use separate colour scales for tree traces and flag marks.
library(ggnewscale)

# Register bundled Lato under a project name to avoid clashes with installed fonts.
font_family <- "pd2env_lato"
register_font(
  name    = font_family,
  plain   = here::here("fonts", "Lato-Regular.ttf"),
  bold    = here::here("fonts", "Lato-Bold.ttf"),
  italic  = here::here("fonts", "Lato-Italic.ttf")
)

# Use a font-aware PNG device for notebook figures.
knitr::opts_chunk$set(dev = "ragg_png")

# Trim the palest batlow colours for a light background.

# Use the full deployment roster so subsets retain their tree colours.
tree_palette <- function(ids) {
  ids    <- sort(unique(as.character(ids)))
  deployments <- get0("deployments", envir = globalenv(), inherits = TRUE)
  roster <- if (is.null(deployments)) character(0) else {
    as.character(deployments$series_id)
  }

  all_ids <- sort(unique(c(roster, ids)))
  setNames(scico(length(all_ids), palette = "batlow", end = 0.9), all_ids)[ids]
}

# Assign colours by deployment year so a plot subset keeps the same colours.
year_colors <- c(
  "#2F6B68", "#6D4A5B", "#8A6B32", "#355F73", "#5C5F2E",
  "#3F567A", "#7A4F68", "#496F75", "#736337"
)

year_palette <- function(years) {
  years <- sort(unique(as.character(years)))
  deployments <- get0("deployments", envir = globalenv(), inherits = TRUE)

  roster <- if (is.null(deployments)) character(0) else {
    dates <- c(deployments$install_date, deployments$removal_date,
               deployments$dbh_date)
    dates <- dates[!is.na(dates)]
    if (any(is.na(deployments$removal_date))) dates <- c(dates, Sys.Date())
    if (length(dates) == 0L) character(0) else as.character(seq(
      as.integer(format(min(dates), "%Y")),
      as.integer(format(max(dates), "%Y"))
    ))
  }

  all_years <- sort(unique(c(roster, years)))
  palette <- setNames(rep(year_colors, length.out = length(all_years)), all_years)
  palette[years]
}

# 03d_'s tree fills and lines share one palette.
scale_fill_tree <- function(ids) {
  scale_fill_manual(values = tree_palette(ids), name = "Tree")
}

# Set guide = "none" when facets already identify the trees.
scale_color_tree <- function(ids, guide = "legend") {
  scale_color_manual(values = tree_palette(ids), name = "Tree", guide = guide)
}

scale_color_year <- function(years, guide = "legend") {
  scale_color_manual(values = year_palette(years), name = "Year", guide = guide)
}

# Name Growth and TWD colours so their mapping is stable across subsets.
series_colors <- c(
  growth = "#355F73",
  twd    = "#8A6B32"
)

qual_colors <- c("#355F73", "#8A6B32", "#6D4A5B", "#2F6B68")

qual_palette <- function(levels) {
  levels <- sort(unique(as.character(levels)))
  palette <- setNames(rep(qual_colors, length.out = length(levels)), levels)
  named_series <- levels[tolower(levels) %in% names(series_colors)]
  palette[named_series] <- series_colors[tolower(named_series)]
  palette
}

scale_color_qual <- function(levels, name = waiver()) {
  scale_color_manual(values = qual_palette(levels), name = name)
}

# Use neutral flag colours and sort codes numerically.
flag_colors <- c("#1A1A1A", "#8C8C8C", "#7B4B2A", "#4D4D4D", "#B08968")

flag_palette <- function(levels) {
  lv  <- unique(as.character(levels))
  num <- suppressWarnings(as.numeric(lv))
  lv  <- if (!any(is.na(num))) lv[order(num)] else sort(lv)
  setNames(rep(flag_colors, length.out = length(lv)), lv)
}

scale_color_flag <- function(levels, name = "Error flag") {
  scale_color_manual(values = flag_palette(levels), name = name)
}

# Place the legend below the panels to keep their width.
legend_compact <- function() {
  theme(
    legend.position   = "bottom",
    legend.direction  = "horizontal",
    legend.key.size   = unit(0.4, "cm"),
    legend.title       = element_text(size = rel(0.75)),
    legend.text        = element_text(size = rel(0.7)),
    legend.box.spacing = unit(0.2, "cm")
  )
}

# Draw raw-signal overlays consistently, including flags, colours and the project clock.
plot_raw_overlay <- function(data, tz, date_labels = "%b") {
  ggplot(data, aes(ts, value, color = tree_id)) +
    geom_line(linewidth = 0.3) +
    geom_point(data = filter(data, errflag != 0),
               shape = 4, color = "black", size = 1.2) +
    scale_color_tree(data$tree_id) +
    scale_x_datetime(timezone = tz, date_breaks = "1 month",
                     date_labels = date_labels) +
    labs(x = paste0("Date (", tz, ")")) +
    legend_compact()
}

# Use a white plot background so saved figures stay legible in dark-mode viewers.
plot_bg <- element_rect(fill = "white", colour = NA)

theme_paper <- function(base_size = 11) {
  theme_classic(base_size = base_size, base_family = font_family) +
    theme(
      axis.text.x     = element_text(angle = 45, hjust = 1),
      plot.background = plot_bg
    )
}
