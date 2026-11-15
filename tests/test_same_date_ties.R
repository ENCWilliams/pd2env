source("helpers_raw_data.R")

make_record <- function(idx = c(0, 1), value = c(100, 101)) {
  data.frame(
    idx = idx,
    ts = as.POSIXct(
      c("2025-06-01 00:00:00", "2025-06-01 00:10:00"),
      tz = "UTC"
    ),
    tz = c(-32, -32),
    t1 = c(20, 20.125),
    t2 = c(-200, -200),
    t3 = c(-200, -200),
    value = value,
    ch8 = c(206, 206),
    errflag = c(0, 0)
  )
}

first <- make_record()
same_observations <- make_record(idx = c(40, 41))
different_observations <- make_record(idx = c(40, 41), value = c(100, 999))

identical_status <- classify_same_date_tie(
  list(first, same_observations), c(1L, 2L)
)
stopifnot(identical(identical_status, "tie_identical"))
require_resolved_same_date_tie(identical_status)

different_status <- classify_same_date_tie(
  list(first, different_observations), c(1L, 2L)
)
stopifnot(identical(different_status, "unresolved_same_date_tie"))
did_stop <- inherits(
  try(require_resolved_same_date_tie(different_status), silent = TRUE),
  "try-error"
)
stopifnot(did_stop)

cat("Same-date tie checks passed.\n")
