source("helpers_deployment.R")

check_site_config <- function() {
  path <- tempfile(fileext = ".csv")
  on.exit(unlink(path), add = TRUE)
  raw <- data.frame(
    sensor_sn = c("sensor_A", "sensor_A", "sensor_B", "sensor_C"),
    tree_id = c("1001", "1003", "1001", "1001"),
    organ = c("trunk", "trunk", "trunk", "branch"),
    install_date = c("2025-06-01", "2025-07-01", "2025-07-01", "2025-06-01"),
    removal_date = c("2025-07-01", "", "", ""),
    use_from = c("", "", "2025-07-03", ""),
    dbh = c("42.3", "", "", ""),
    dbh_date = c("2025-06-01", "", "", "")
  )
  utils::write.csv(raw, path, row.names = FALSE)
  original_hash <- tools::md5sum(path)
  column_map <- stats::setNames(names(raw), names(raw))
  load_site <- function(site_id, mapping = column_map) {
    load_deployment_metadata(
      path, site_id = site_id, column_map = mapping,
      offset_days = 1, dbh_unit = "cm"
    )
  }
  expect_error <- function(expr, message) {
    result <- tryCatch(force(expr), error = identity)
    stopifnot(inherits(result, "error"),
              grepl(message, conditionMessage(result), fixed = TRUE))
  }

  deployments <- load_site(" site_demo ")
  stopifnot(
    identical(deployment_metadata_fields, names(raw)),
    identical(names(utils::read.csv("templates/deployment_metadata.csv")), names(raw)),
    identical(deployments$site_id, rep("site_demo", 4L)),
    identical(deployments$series_id, c("1001t", "1003t", "1001t", "1001b")),
    identical(deployments$effective_start,
              as.Date(c("2025-06-02", "2025-07-02", "2025-07-03", "2025-06-02"))),
    identical(deployments$dbh, c(42.3, NA_real_, NA_real_, NA_real_)),
    identical(tools::md5sum(path), original_hash)
  )
  for (invalid in list(NULL, character(), NA_character_, "", " ", 1,
                       c("site_demo", "site_other"))) {
    expect_error(load_site(invalid), "site_id must be one nonempty string")
  }
  mixed <- deployments
  mixed$site_id[2] <- "site_other"
  expect_error(validate_deployment_metadata(mixed), "one site_id per run")

  observations <- data.frame(
    sensor_sn = c(rep("sensor_A", 4L), "sensor_B", "sensor_B", "sensor_C", "sensor_A"),
    ts = as.POSIXct(paste(c(
      "2025-06-01", "2025-06-02", "2025-07-01", "2025-07-02",
      "2025-07-02", "2025-07-03", "2025-06-02", "2025-05-31"
    ), "08:00:00"), tz = "UTC"),
    value = seq_len(8L)
  )
  assigned <- assign_deployments(observations, deployments, tz = "Etc/GMT+8")
  stopifnot(
    identical(assigned[names(observations)], observations),
    identical(assigned$deployment_status, c(
      "before_use_from", "retained", "before_use_from", "retained",
      "before_use_from", "retained", "retained", "unmatched_deployment"
    )),
    identical(assigned$series_id[assigned$deployment_keep], c("1001t", "1003t", "1001t", "1001b")),
    all(assigned$site_id[assigned$deployment_keep] == "site_demo")
  )

  # Existing private CSVs can keep unmapped extra columns without being edited.
  raw$site_id <- "site_demo"
  utils::write.csv(raw, path, row.names = FALSE)
  stopifnot(identical(load_site("site_demo"), deployments))
  names(raw)[1] <- "logger"
  utils::write.csv(raw, path, row.names = FALSE)
  column_map["sensor_sn"] <- "logger"
  stopifnot(identical(load_site("site_demo"), deployments))
}

check_site_config()
cat("Single-site deployment configuration checks passed.\n")
