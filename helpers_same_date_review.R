# Match the nth occurrence in one file to the nth in the other, including repeated timestamps.
review_occurrences <- function(codes) {
  tibble::tibble(code = codes) |>
    dplyr::mutate(occurrence = dplyr::row_number(), .by = code)
}

review_file_pair <- function(rows, other, export, keep) {
  full <- provenance_comparison_codes(rows, other, full_record = TRUE)
  measurements <- provenance_comparison_codes(rows, other)
  at <- vctrs::vec_match(review_occurrences(full$a), review_occurrences(full$b))
  shared_length <- min(length(full$a), length(full$b))
  same_start <- sum(dplyr::cumall(head(full$a, shared_length) == head(full$b, shared_length)))
  rows |>
    dplyr::transmute(export, if_kept = keep, source_row, index, datetime, tz, temp, t2, t3,
      um, sensor, error, matching_row = other$source_row[at], in_shared_start = dplyr::row_number() <= same_start,
      date_only_in_export = !as.Date(datetime) %in% as.Date(other$datetime),
      comparison = dplyr::case_when(
        !is.na(at) ~ "Same record",
        full$a %in% full$b ~ "Additional repetition",
        measurements$a %in% measurements$b ~ "Flag or time-zone code differs",
        datetime %in% other$datetime ~ "Different measurements",
        TRUE ~ "Timestamp only in this export"))
}

# Each run consists of consecutive saved readings matched to distinct, increasing reference positions.
review_sensor_runs <- function(rows, reference, export, source, kind, sensor_sn, connection) {
  codes <- provenance_comparison_codes(rows, reference)
  at <- vctrs::vec_match(review_occurrences(codes$a), review_occurrences(codes$b))
  present <- which(!is.na(at))
  tibble::tibble(position = present, at = at[present]) |>
    dplyr::mutate(run = cumsum(dplyr::coalesce(position != dplyr::lag(position) + 1L |
      at <= dplyr::lag(at), TRUE))) |>
    dplyr::summarise(export = .env$export, reference = .env$source, kind = .env$kind,
      sensor_sn = .env$sensor_sn, connection = .env$connection, readings = dplyr::n(),
      first_row = rows$source_row[dplyr::first(position)], last_row = rows$source_row[dplyr::last(position)],
      first_time = rows$datetime[dplyr::first(position)], last_time = rows$datetime[dplyr::last(position)],
      reference_first_row = .env$reference$source_row[dplyr::first(at)],
      reference_last_row = .env$reference$source_row[dplyr::last(at)], .by = run) |>
    dplyr::select(-run)
}

review_choice_sources <- function(result, candidates, readings) {
  # A whole-file verification already supplies the source for all readings in a verified candidate.
  targets <- dplyr::filter(candidates, identity != "direct_verified")
  matches <- list()
  skipped <- character()
  logs <- result$state$raw_index |>
    dplyr::filter((filename_sn %in% candidates$filename_sn & download_date %in% candidates$download_date) |
      file_id %in% c(result$matches[["evidence_id"]][result$matches[["file_id"]] %in% candidates$file_id],
                     result$attempts[["evidence_id"]][result$attempts[["file_id"]] %in% candidates$file_id]))
  logs <- logs |> dplyr::mutate(label = dplyr::if_else(duplicated(file) | duplicated(file, fromLast = TRUE), path, file))
  for (i in seq_len(nrow(targets))) {
    target <- targets[i, ]
    rows <- readings[[target$file_id]]
    for (j in seq_len(nrow(logs))) {
      decoded <- provenance_cache_packets(result$state, logs$file_id[j])
      if (nzchar(decoded$problem) || !nrow(decoded$rows)) {
        skipped <- c(skipped, paste(logs$label[j], "has no usable decoded record.", decoded$problem))
        next
      }
      blocks <- decoded$rows |>
        dplyr::mutate(part = dplyr::consecutive_id(block, sn, preceding_tag_sn))
      for (block in dplyr::group_split(blocks, part)) {
        if (any(nzchar(block$decode_issue)) || is.na(block$sn[1])) {
          skipped <- c(skipped, paste(logs$label[j], "block", block$block[1], "has incomplete decoding or sensor identification."))
          next
        }
        matches[[length(matches) + 1L]] <- review_sensor_runs(rows, block, target$label,
          paste(logs$label[j], "block", block$block[1]), "Download block", block$sn[1], block$preceding_tag_sn[1])
      }
    }
    refs <- result$files |>
      dplyr::filter(identity %in% c("direct_verified", "reviewed_identity"), !identity_hold,
        !empty, !file_id %in% candidates$file_id, accepted_sn != target$group_sn)
    for (j in seq_len(nrow(refs))) {
      ref <- refs[j, ]
      parsed <- provenance_cache_export(result$state, ref$file_id)
      if (nzchar(parsed$problem) || parsed$invalid_rows || parsed$ambiguous_rows) {
        skipped <- c(skipped, paste(ref$file, "has unreadable rows or ambiguous dates."))
        next
      }
      overlap <- dplyr::filter(parsed$rows, datetime >= min(rows$datetime), datetime <= max(rows$datetime))
      if (nrow(overlap)) {
        name <- if (sum(refs$file == ref$file) > 1L) ref$path else ref$file
        matches[[length(matches) + 1L]] <- review_sensor_runs(rows, overlap, target$label,
          name, "Verified or reviewed export", ref$accepted_sn, NA_character_)
      }
    }
  }
  list(runs = dplyr::bind_rows(matches), skipped = unique(skipped))
}

review_file_choice <- function(result, evidence, report_dir) {
  files <- evidence$files |>
    dplyr::filter(eligible, !empty, !review_excluded, disposition != "redundant")
  if (nrow(files) < 2L) return(NULL)
  provenance_assert_sources(result, hashes = FALSE)
  stem <- paste0("same_date_", gsub("[^a-zA-Z0-9_-]", "_", sub("^selection:", "", evidence$case$case_id)))
  paths <- file_choice_report_paths(report_dir, stem)
  summary_path <- file.path(report_dir, paste0(stem, "_summary.rds"))
  # Bump the report version when the comparison rules or displayed evidence change.
  signature <- provenance_text_hash(list(report_version = 1L, result$signature, result$files, result$attempts, evidence))
  if (file.exists(summary_path) && all(file.exists(paths))) {
    saved <- tryCatch(readRDS(summary_path), error = function(e) NULL)
    if (is.list(saved) && identical(saved$signature, signature) &&
        identical(saved$hashes, unname(tools::sha256sum(paths)))) {
      return(list(notes = saved$notes, tables = saved$tables, path = paths[1]))
    }
  }

  files$label <- if (anyDuplicated(files$file)) files$path else files$file
  usable <- dplyr::filter(files, invalid_rows == 0, ambiguous_rows == 0, read_problem == "", !is.na(sha256))
  notes <- character()
  omitted <- setdiff(files$label, usable$label)
  if (length(omitted)) notes <- paste("Unreadable rows or ambiguous dates prevent comparison of", omitted)
  tables <- provenance_case_tables(evidence)
  verified <- dplyr::filter(files, identity == "direct_verified")
  if (nrow(verified) == 1L) {
    notes <- c(paste(verified$label, "is the only candidate whose entire export matches a download block with a consistent sensor label."), notes)
  }
  detail <- runs <- tibble::tibble()
  if (nrow(usable) >= 2L) {
    readings <- stats::setNames(lapply(usable$file_id, function(id) provenance_cache_export(result$state, id)$rows), usable$file_id)
    pairs <- tidyr::expand_grid(from = seq_len(nrow(usable)), keep = seq_len(nrow(usable))) |>
      dplyr::filter(from != keep)
    detail <- purrr::map2_dfr(pairs$from, pairs$keep, function(from, keep) {
      review_file_pair(readings[[from]], readings[[keep]], usable$label[from], usable$label[keep])
    })
    counts <- detail |>
      dplyr::summarise(compared_with = dplyr::first(export), same_rows = sum(comparison == "Same record"),
        different_measurements = sum(comparison == "Different measurements"),
        flag_or_zone_differs = sum(comparison == "Flag or time-zone code differs"),
        extra_repetitions = sum(comparison == "Additional repetition"),
        timestamps_lost = dplyr::n_distinct(datetime[comparison == "Timestamp only in this export"]),
        whole_dates_lost = dplyr::n_distinct(as.Date(datetime[date_only_in_export])),
        .by = c(if_kept, export)) |> dplyr::select(-export) |> dplyr::arrange(if_kept, compared_with)
    tables[["What each whole-file choice would leave out (pairwise)"]] <- counts
    totals <- detail |> dplyr::summarise(times = dplyr::n_distinct(datetime[comparison == "Timestamp only in this export"]),
      dates = dplyr::n_distinct(as.Date(datetime[date_only_in_export])), .by = if_kept) |> dplyr::arrange(if_kept)
    notes <- c(notes, sprintf("Keeping %s would leave out %s distinct timestamps and %s whole calendar dates found in the alternatives compared here.",
      totals$if_kept, format(totals$times, big.mark = ",", trim = TRUE), format(totals$dates, big.mark = ",", trim = TRUE)))
    prefix <- detail |> dplyr::filter(in_shared_start, export < if_kept) |>
      dplyr::summarise(matching_start_rows = dplyr::n(), first_recorded_time = dplyr::first(datetime),
        last_recorded_time = dplyr::last(datetime), .by = c(export, if_kept))
    if (nrow(prefix)) {
      tables[["Identical readings at the start of both files (file index omitted)"]] <- prefix
      notes <- c(notes, sprintf("%s and %s begin with %s matching readings through %s.",
        prefix$export, prefix$if_kept, format(prefix$matching_start_rows, big.mark = ",", trim = TRUE), prefix$last_recorded_time))
    }
    lost <- detail |> dplyr::filter(comparison == "Timestamp only in this export")
    if (nrow(lost)) {
      tables[["Timestamps lost if you keep the named file"]] <- lost |>
        dplyr::summarise(timestamps = dplyr::n_distinct(datetime),
          recorded_times = if (timestamps <= 8L) paste(format(sort(unique(datetime)), "%Y-%m-%d %H:%M:%S"), collapse = ", ") else
            paste(format(min(datetime)), "through", format(max(datetime)), "(see readings CSV for individual times)"),
          .by = c(if_kept, export))
    }
    sources <- review_choice_sources(result, usable, readings)
    runs <- sources$runs
    supported <- tibble::tibble()
    unchecked_times <- lost |> dplyr::filter(!export %in% usable$label[usable$identity == "direct_verified"]) |>
      dplyr::distinct(if_kept, export, datetime)
    if (nrow(runs)) {
      longest <- runs |>
        dplyr::group_by(export, kind, sensor_sn, connection) |>
        dplyr::slice_max(readings, n = 1, with_ties = FALSE) |> dplyr::ungroup()
      tables[["Longest run for each download sensor and connection, and longest separate export match"]] <- longest |>
        dplyr::filter(kind == "Download block" | readings == max(readings), .by = c(export, kind)) |>
        dplyr::arrange(export, dplyr::desc(readings)) |>
        dplyr::select(export, reference, sensor_sn, connection, readings, first_row, last_row, first_time, last_time)
      other <- dplyr::filter(longest, kind == "Verified or reviewed export") |>
        dplyr::slice_max(readings, by = export, n = 1, with_ties = TRUE)
      if (nrow(other)) notes <- c(notes, sprintf(
        "In %s, %s consecutive readings match the separate export %s for sensor %s.",
        other$export, format(other$readings, big.mark = ",", trim = TRUE), other$reference, other$sensor_sn))
      linked <- lost |>
        dplyr::inner_join(runs, by = dplyr::join_by(export, source_row >= first_row, source_row <= last_row),
          relationship = "many-to-many")
      unchecked_times <- dplyr::anti_join(unchecked_times, linked, by = c("if_kept", "export", "datetime"))
      supported <- linked |> dplyr::summarise(matched_timestamps = dplyr::n_distinct(datetime),
          .by = c(if_kept, export, kind, sensor_sn, connection))
      conflicts <- dplyr::filter(supported, !is.na(connection), connection != sensor_sn)
      if (nrow(conflicts)) notes <- c(notes, sprintf(
        "Of the timestamps lost by keeping %s, %s match readings in %s under download header %s with connection tag %s. The two identifiers disagree.",
        conflicts$if_kept, conflicts$matched_timestamps, conflicts$export, conflicts$sensor_sn, conflicts$connection))
    }
    whole <- lost |> dplyr::inner_join(dplyr::select(usable, export = label, kind = identity, sensor_sn = accepted_sn), by = "export") |>
      dplyr::filter(kind == "direct_verified") |>
      dplyr::summarise(matched_timestamps = dplyr::n_distinct(datetime), .by = c(if_kept, export, kind, sensor_sn))
    supported <- dplyr::bind_rows(supported, whole)
    if (nrow(supported)) tables[["Sensor evidence for timestamps that would be lost"]] <- supported
    if (nrow(unchecked_times)) tables[["Lost timestamps with no measurement match in the checked sources"]] <-
      dplyr::count(unchecked_times, if_kept, export, name = "unexplained_timestamps")
    if (!nrow(runs) && any(usable$identity != "direct_verified")) {
      notes <- c(notes, "No exact timestamp and measurement matches were found in the usable reference sources checked.")
    }
    notes <- c(notes, sources$skipped)
  }
  notes <- c(notes, "Each comparison uses the time as recorded in the file. Same rows agree on all fields except the file index, counting duplicate occurrences separately. Different measurements are rows at a shared timestamp with a different measurement combination.",
    "For candidates without a directly verified whole-file match, partial matches use recorded time and all measurement channels. Repeated identical readings are paired by occurrence. Each run follows consecutive candidate readings in reference order. The download header supplies the sensor number. A different connection tag is conflicting evidence. Short or overlapping matches can occur in multiple sources.")
  title <- paste("Same-date review for", files$group_sn[1], "on", files$download_date[1])
  # Finish all four files before replacing the previous report, with its summary last.
  dir.create(report_dir, recursive = TRUE, showWarnings = FALSE)
  staging <- tempfile("case_", tmpdir = report_dir)
  dir.create(staging)
  on.exit(unlink(staging, recursive = TRUE), add = TRUE)
  staged <- file.path(staging, basename(paths))
  write_file_choice_report(staging, stem, title, notes, tables, detail, runs)
  hashes <- unname(tools::sha256sum(staged))
  staged_summary <- file.path(staging, basename(summary_path))
  saveRDS(list(signature = signature, hashes = hashes, notes = notes, tables = tables), staged_summary)
  fs::file_move(c(staged, staged_summary), c(paths, summary_path))
  list(notes = notes, tables = tables, path = paths[1])
}

file_choice_report_paths <- function(report_dir, stem) {
  file.path(report_dir, paste0(stem, c(".html", "_readings.csv", "_sensor_matches.csv")))
}

write_file_choice_report <- function(report_dir, stem, title, notes, tables, detail, runs) {
  dir.create(report_dir, recursive = TRUE, showWarnings = FALSE)
  paths <- file_choice_report_paths(report_dir, stem)
  recorded_clock <- function(time) format(time, "%Y-%m-%d %H:%M:%S", tz = "UTC")
  detail <- if (nrow(detail)) dplyr::mutate(detail, datetime = recorded_clock(datetime)) else tibble::tibble(comparison = character())
  runs <- if (nrow(runs)) dplyr::mutate(runs, dplyr::across(c(first_time, last_time), recorded_clock)) else tibble::tibble(reference = character())
  readr::write_csv(detail, paths[2], na = "")
  readr::write_csv(runs, paths[3], na = "")
  links <- paths[c(FALSE, nrow(detail) > 0L, nrow(runs) > 0L)]
  tags <- htmltools::tags
  body <- htmltools::tagList(tags$head(tags$title(title), tags$style(
    "body{font:16px/1.45 system-ui,sans-serif;margin:2rem;color:#192821}table{border-collapse:collapse;margin-bottom:1.5rem}th,td{padding:.4rem .65rem;border-bottom:1px solid #ccd4ce;text-align:left;vertical-align:top}th{background:#eef4ef}h2{font-size:1.1rem}")),
    tags$h1(title), tags$h2("Evidence for the file choice"), lapply(notes, tags$p),
    lapply(names(tables), function(name) tags$section(style = "overflow-x:auto", tags$h2(name),
      htmltools::HTML(knitr::kable(tables[[name]], format = "html", escape = TRUE,
        col.names = gsub("_", " ", names(tables[[name]])), format.args = list(big.mark = ","))))),
    lapply(links, function(path) tags$p(tags$a(href = basename(path), if (path == paths[2])
      "All readings, timestamps and matching source rows (CSV)" else "All ordered sensor matches and reference rows (CSV)"))))
  htmltools::save_html(tags$html(body), paths[1])
  paths[1]
}
