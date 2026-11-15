source("helpers_deployment.R")

deployments <- data.frame(
  tree_id = c("1001", "1003", "1001"),
  organ = c("trunk", "Branch", "trunk")
)
named <- add_deployment_series_ids(deployments)
stopifnot(
  identical(named$series_id, c("1001t", "1003b", "1001t")),
  identical(named[names(deployments)], deployments),
  identical(
    vapply(series_output_filename(named$series_id), get_series_id,
           character(1), USE.NAMES = FALSE),
    named$series_id
  )
)

expect_collision <- function(x) {
  result <- tryCatch(add_deployment_series_ids(x), error = identity)
  stopifnot(
    inherits(result, "error"),
    grepl("Generated series_id collision", conditionMessage(result), fixed = TRUE)
  )
}

same_initial <- deployments[c(1L, 3L), ]
same_initial$organ <- c("trunk", "twig")
expect_collision(same_initial)

case_collision <- deployments[c(1L, 3L), ]
case_collision$tree_id <- c("tree_A", "tree_a")
expect_collision(case_collision)

cat("Derived series-name checks passed.\n")
