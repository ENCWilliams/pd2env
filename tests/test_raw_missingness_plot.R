library(dplyr)
library(tidyr)
library(lubridate)
library(ggplot2)
source("tests/test_raw_completeness.R")

lines <- readLines("01b_merge_full_series.Rmd", warn = FALSE)
start <- which(startsWith(lines, "```{r raw-missingness-plot,")) + 1L
end <- which(seq_along(lines) > start & lines == "```")[1L] - 1L
plot_code <- parse(text = lines[start:end])
plot_env <- new.env()
plot_env$raw_completeness <- result
plot_env$report_path <- function(filename) tempfile(fileext = ".png")
plot_env$print <- function(x) invisible(x)
eval(plot_code, envir = plot_env)

plot_data <- plot_env$missingness_plot_data
stopifnot(
  all(c("2", "3") %in% plot_data$tree_id),
  all(plot_data$missing_fraction[plot_data$series_id == "2b" &
        !is.na(plot_data$missing_fraction)] == 1),
  all(plot_data$missing_fraction[plot_data$series_id == "3t" &
        !is.na(plot_data$missing_fraction)] == 0),
  is.na(plot_data$missing_fraction[plot_data$series_id == "1t" &
        plot_data$local_date == as.Date("2024-01-02")]),
  file.exists(plot_env$p), file.info(plot_env$p)$size > 0
)

# Exercise the empty result without trying to draw a misleading empty map.
plot_env$raw_completeness$daily <- empty_daily_raw_completeness()
eval(plot_code, envir = plot_env)
cat("Raw missingness plot checks passed.\n")
