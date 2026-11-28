# CRAN reproduced the dendrometeR 1.1.1 gap-filling bug on its own dmED data: https://www.stats.ox.ac.uk/pub/bdr/donttest/dendrometeR.out
dendrometer_fill_gaps <- local({
  fill <- dendrometeR::fill_gaps
  if (utils::packageVersion("dendrometeR") == "1.1.1") {
    # dendro.resolution() subtracts successive timestamps and returns a difftime. R rejects 24 divided by a difftime before gap filling starts.
    original <- quote(period.var <- 24 / resolution)
    step <- which(vapply(as.list(body(fill)), identical, logical(1), y = original))
    stopifnot("Expected one sampling-frequency calculation in dendrometeR 1.1.1." = length(step) == 1L)

    # Convert the detected spacing to numeric hours. A 15-minute interval gives 24 / 0.25 = 96 readings per day.
    body(fill)[[step]] <- quote(period.var <- 24 / as.numeric(resolution, units = "hours"))
  }
  fill
})
