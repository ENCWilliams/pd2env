source("helpers_raw_completeness.R")

for (value in c(5, 10, 15, 60)) {
  stopifnot(identical(
    validate_expected_raw_sampling_interval(value), as.integer(value)
  ))
}
for (value in c(0, 7, 2.5, NA_real_)) {
  failed <- try(validate_expected_raw_sampling_interval(value), silent = TRUE)
  stopifnot(inherits(failed, "try-error"))
}

tz <- "Etc/GMT+8"
hourly_slots <- function(day, days = 1L) {
  seq(
    as.POSIXct(paste(day, "00:00:00"), tz = tz),
    by = "hour", length.out = 24L * days
  )
}

deployments <- data.frame(
  series_id = c("1t", "1t", "2b", "3t", "4t", "5t"),
  site_id = rep("synthetic", 6),
  tree_id = c("1", "1", "2", "3", "4", "5"),
  organ = c("trunk", "trunk", "branch", "trunk", "trunk", "trunk"),
  effective_start = as.Date(c(
    "2023-12-31", "2024-01-03", "2024-01-01",
    "2024-01-01", "2024-01-01", "2024-01-01"
  )),
  removal_date = as.Date(c(
    "2024-01-02", "2024-01-05", "2024-01-03",
    "2024-01-02", "2024-01-02", NA
  )),
  stringsAsFactors = FALSE
)

series_1_2023 <- hourly_slots("2023-12-31")[-13]
series_1_2024 <- hourly_slots("2024-01-04")
series_3 <- c(hourly_slots("2024-01-01"), hourly_slots("2024-01-01")[1])
series_4 <- c(
  hourly_slots("2024-01-01"),
  as.POSIXct("2024-01-01 00:30:00", tz = tz)
)
series_5 <- c(
  hourly_slots("2024-01-01", days = 2),
  as.POSIXct("2024-01-03 12:00:00", tz = tz)
)

make_observations <- function(series_id, tree_id, organ, timestamps) {
  data.frame(
    series_id = rep(series_id, length(timestamps)),
    site_id = rep("synthetic", length(timestamps)),
    tree_id = rep(tree_id, length(timestamps)),
    organ = rep(organ, length(timestamps)),
    ts = timestamps,
    stringsAsFactors = FALSE
  )
}

observations <- rbind(
  make_observations("1t", "1", "trunk", c(series_1_2023, series_1_2024)),
  make_observations("3t", "3", "trunk", series_3),
  make_observations("4t", "4", "trunk", series_4),
  make_observations("5t", "5", "trunk", series_5)
)

result <- compute_annual_raw_completeness(
  observations = observations,
  deployments = deployments,
  coverage_end_date = as.Date("2024-01-03"),
  expected_interval_minutes = 60,
  tz = tz
)
summary <- result$summary

row_1_2023 <- summary[summary$series_id == "1t" & summary$year == 2023, ]
stopifnot(
  nrow(row_1_2023) == 1L,
  row_1_2023$expected_intervals == 24L,
  row_1_2023$expected_interval_minutes == 60L,
  row_1_2023$missing_intervals == 1L,
  row_1_2023$longest_missing_minutes == 60L
)

row_1_2024 <- summary[summary$series_id == "1t" & summary$year == 2024, ]
stopifnot(
  row_1_2024$eligible_days == 3L,
  row_1_2024$missing_intervals == 48L,
  row_1_2024$full_missing_days == 2L,
  row_1_2024$longest_full_missing_days == 1L,
  row_1_2024$longest_missing_minutes == 1440L
)

row_2 <- summary[summary$series_id == "2b", ]
stopifnot(
  row_2$observed_intervals == 0L,
  row_2$missing_intervals == 48L,
  row_2$full_missing_days == 2L,
  row_2$longest_full_missing_days == 2L,
  row_2$longest_missing_hours == 48
)

row_3 <- summary[summary$series_id == "3t", ]
stopifnot(
  row_3$observed_intervals == 24L,
  row_3$missing_intervals == 0L,
  !row_3$any_gap,
  row_3$longest_missing_minutes == 0L,
  row_3$full_missing_days == 0L,
  row_3$completeness_valid
)

row_4 <- summary[summary$series_id == "4t", ]
stopifnot(
  row_4$missing_intervals == 0L,
  row_4$off_grid_observations == 1L,
  !row_4$completeness_valid,
  nrow(result$off_grid) == 1L,
  result$off_grid$series_id == "4t"
)

row_5 <- summary[summary$series_id == "5t", ]
stopifnot(
  row_5$eligible_days == 2L,
  row_5$expected_intervals == 48L,
  row_5$missing_intervals == 0L,
  row_5$coverage_end_date == as.Date("2024-01-02")
)

five_minute_deployment <- data.frame(
  series_id = "6t", site_id = "synthetic", tree_id = "6", organ = "trunk",
  effective_start = as.Date("2024-02-01"),
  removal_date = as.Date("2024-02-02"), stringsAsFactors = FALSE
)
five_minute_observations <- make_observations(
  "6t", "6", "trunk",
  seq(
    as.POSIXct("2024-02-01 00:00:00", tz = tz),
    by = "5 min", length.out = 288L
  )
)
five_minute_result <- compute_annual_raw_completeness(
  observations = five_minute_observations,
  deployments = five_minute_deployment,
  coverage_end_date = as.Date("2024-02-02"),
  expected_interval_minutes = 5,
  tz = tz
)$summary
stopifnot(
  five_minute_result$expected_intervals == 288L,
  five_minute_result$expected_interval_minutes == 5L,
  five_minute_result$missing_intervals == 0L,
  five_minute_result$completeness_valid
)

daily <- result$daily
stopifnot(
  nrow(daily[daily$series_id == "2b", ]) == 2L,
  all(daily$missing_fraction[daily$series_id == "2b"] == 1),
  all(daily$missing_fraction[daily$series_id == "3t"] == 0),
  !any(daily$series_id == "1t" & daily$local_date == as.Date("2024-01-02"))
)
stopifnot(isTRUE(all.equal(
  daily$missing_fraction[daily$series_id == "1t" &
    daily$local_date == as.Date("2023-12-31")], 1 / 24
)))

no_observations <- compute_annual_raw_completeness(
  observations[FALSE, ], deployments, as.Date("2024-01-03"), 60, tz
)
stopifnot(
  all(no_observations$daily$missing_fraction == 1),
  all(no_observations$summary$observed_intervals == 0L)
)

# Off-grid readings are not a full day with zero retained observations.
off_grid_only <- compute_annual_raw_completeness(
  observations = make_observations(
    "4t", "4", "trunk", as.POSIXct("2024-01-01 00:30:00", tz = tz)
  ),
  deployments = deployments[deployments$series_id == "4t", ],
  coverage_end_date = as.Date("2024-01-02"),
  expected_interval_minutes = 60, tz = tz
)
stopifnot(
  off_grid_only$daily$missing_fraction == 1,
  off_grid_only$daily$off_grid_observations == 1L,
  off_grid_only$summary$full_missing_days == 0L,
  !off_grid_only$summary$completeness_valid
)

cat("raw completeness tests passed\n")
