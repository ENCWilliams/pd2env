# Whole-file provenance and same-date selection. Sources are read-only.
provenance_hash <- function(path) digest::digest(file = path, algo = "sha256", serialize = FALSE)
provenance_text_hash <- function(x) digest::digest(x, algo = "sha256")
provenance_counts <- function(stage, ...) {
  counts <- list(...)
  cat(stage, ": ", paste(paste0(names(counts), " = ", unlist(counts)), collapse = "; "), "\n", sep = "")
  invisible(counts)
}

provenance_inventory <- function(roots, role) {
  roots <- unique(normalizePath(roots, winslash = "/", mustWork = TRUE))
  paths <- unique(unlist(lapply(roots, list.files, recursive = TRUE, all.files = TRUE,
                                full.names = TRUE), use.names = FALSE))
  paths <- sort(normalizePath(paths[!file.info(paths)$isdir], winslash = "/", mustWork = TRUE))
  if (!length(paths)) return(tibble::tibble())
  name <- basename(paths)
  parsed <- stringr::str_match(name, stringr::regex(
    "^(?:data|command|binary)_([0-9]{8})_([0-9]{4}_[0-9]{2}_[0-9]{2})(?:_([0-9]+))?(?: \\(([0-9]+)\\))?\\.csv$", ignore_case = TRUE))
  date <- as.Date(gsub("_", "-", parsed[, 3], fixed = TRUE), format = "%Y-%m-%d")
  kind <- dplyr::case_when(
    stringr::str_detect(name, stringr::regex("^data_.*\\.csv$", ignore_case = TRUE)) ~ "data",
    stringr::str_detect(name, stringr::regex("^command_", ignore_case = TRUE)) ~ "command",
    stringr::str_detect(name, stringr::regex("^binary_", ignore_case = TRUE)) ~ "binary",
    stringr::str_detect(name, stringr::regex("^logsave.*\\.csv$", ignore_case = TRUE)) ~ "ledger",
    .default = "support"
  )
  info <- file.info(paths)
  fingerprints <- lapply(paths, function(path) tryCatch(list(hash = provenance_hash(path), problem = ""),
    error = function(e) list(hash = NA_character_, problem = conditionMessage(e))))
  tibble::tibble(file_id = paste0("f_", vapply(paths, function(x) substr(provenance_text_hash(x), 1, 12), character(1))),
    path = paths, file = name, folder = dirname(paths), role = role, kind = kind,
    filename_sn = parsed[, 2], download_date = date,
    suffix = ifelse(is.na(parsed[, 4]), -1L, as.integer(parsed[, 4])),
    copy_number = ifelse(is.na(parsed[, 5]), 0L, as.integer(parsed[, 5])),
    bytes = info$size, modified = format(info$mtime, "%Y-%m-%dT%H:%M:%OS6Z", tz = "UTC"),
    sha256 = vapply(fingerprints, `[[`, character(1), "hash"),
    hash_problem = vapply(fingerprints, `[[`, character(1), "problem"))
}

provenance_read_export <- function(path, allow_mdy = TRUE) {
  lines <- readLines(path, warn = FALSE)
  physical <- which(nzchar(stringr::str_trim(lines)))
  text <- lines[physical]
  marker <- grepl("^file is empty[.!]?$", stringr::str_trim(text), ignore.case = TRUE)
  out <- list(rows = tibble::tibble(), empty = !length(text) || all(marker),
              blank_lines = length(lines) - length(text), marker_rows = sum(marker),
              nonblank_hash = provenance_text_hash(text), invalid_rows = 0L,
              ambiguous_rows = 0L, problem = "")
  if (out$empty) return(out)
  fields <- stringr::str_split_fixed(text, stringr::fixed(";"), 10)
  separators <- stringr::str_count(text, stringr::fixed(";"))
  shaped <- separators == 8L | (separators == 9L & !nzchar(stringr::str_trim(fields[, 10])))
  rows <- tibble::as_tibble(fields[, 1:9, drop = FALSE], .name_repair = "minimal")
  names(rows) <- c("index", "datetime", "tz", "temp", "t2", "t3", "um", "sensor", "error")
  clock <- stringr::str_trim(rows$datetime)
  year_first <- grepl("^[0-9]{4}[./-]", clock)
  y <- d <- m <- .POSIXct(rep(NA_real_, length(clock)), tz = "UTC")
  if (any(year_first)) y[year_first] <- suppressWarnings(lubridate::ymd_hms(clock[year_first], truncated = 3, quiet = TRUE))
  if (any(!year_first)) {
    d[!year_first] <- suppressWarnings(lubridate::dmy_hms(clock[!year_first], truncated = 3, quiet = TRUE))
    if (allow_mdy) m[!year_first] <- suppressWarnings(lubridate::mdy_hms(clock[!year_first], truncated = 3, quiet = TRUE))
  }
  rows$datetime <- dplyr::coalesce(y, d, m)
  rows$datetime_mdy <- dplyr::coalesce(y, m, d)
  rows$ambiguous <- !is.na(d) & !is.na(m) & d != m
  numeric_names <- setdiff(names(rows), c("datetime", "datetime_mdy", "ambiguous"))
  rows[numeric_names] <- lapply(rows[numeric_names], function(x) suppressWarnings(as.numeric(gsub(",", ".", stringr::str_trim(x), fixed = TRUE))))
  bad_numeric <- Reduce(`|`, lapply(rows[numeric_names], function(x) !is.finite(x)))
  rows$source_row <- physical
  rows$issue <- ifelse(!shaped | marker, "Malformed record or mixed empty marker",
                       ifelse(is.na(rows$datetime), "Unparseable timestamp", ifelse(bad_numeric, "Invalid numeric field", "")))
  out$rows <- rows
  out$invalid_rows <- sum(nzchar(rows$issue))
  out$ambiguous_rows <- sum(rows$ambiguous)
  out
}

provenance_keys <- function(rows, full_record = FALSE, mdy = FALSE) {
  fields <- if (full_record) c("datetime", "tz", "temp", "t2", "t3", "um", "sensor", "error") else
    c("datetime", "temp", "t2", "t3", "um", "sensor")
  values <- rows[fields]
  values$datetime <- as.numeric(if (mdy && "datetime_mdy" %in% names(rows)) rows$datetime_mdy else rows$datetime)
  do.call(paste, c(lapply(values, function(x) { x[x == 0] <- 0; sprintf("%.17g", x) }), sep = "|"))
}

# Shared numeric codes avoid repeatedly formatting readings as text.
provenance_comparison_codes <- function(a, b, full_record = FALSE, mdy = FALSE) {
  fields <- if (full_record) c("datetime", "tz", "temp", "t2", "t3", "um", "sensor", "error") else
    c("datetime", "temp", "t2", "t3", "um", "sensor")
  values <- lapply(list(a, b), function(rows) {
    out <- rows[fields]
    out$datetime <- as.numeric(if (mdy) rows$datetime_mdy else rows$datetime)
    out
  })
  codes <- dplyr::bind_rows(values) |>
    dplyr::group_by(dplyr::across(dplyr::everything())) |>
    dplyr::group_indices()
  list(a = head(codes, nrow(a)), b = tail(codes, nrow(b)))
}

# Return one raw position per saved occurrence; never collapse repeated records.
provenance_align <- function(saved, downloaded) {
  positions <- integer(length(saved))
  if (!length(saved) || length(downloaded) < length(saved)) return(positions[FALSE])
  sample <- unique(c(1L, ceiling(length(saved) / 2), length(saved)))
  if (!all(saved[sample] %in% downloaded)) return(positions[FALSE])
  at <- 1L
  for (i in seq_along(downloaded)) {
    if (downloaded[i] == saved[at]) {
      positions[at] <- i
      at <- at + 1L
      if (at > length(saved)) return(positions)
    }
  }
  positions[FALSE]
}

# Compare complete downloads for one sensor before applying any measurement filters.
find_containing_downloads <- function(downloads) {
  matches <- rep(NA_character_, nrow(downloads))
  if (nrow(downloads) < 2L) return(matches)
  records <- lapply(downloads$path, function(path) {
    parsed <- provenance_read_export(path, allow_mdy = FALSE)
    if (parsed$empty) return(character())
    rows <- parsed$rows
    valid <- rows$issue == ""
    keys <- character(nrow(rows))
    keys[valid] <- provenance_keys(rows[valid, ], full_record = TRUE)
    # A record that cannot be parsed must match its original text to count as present.
    if (any(!valid)) keys[!valid] <- paste0("raw:", readLines(path, warn = FALSE)[rows$source_row[!valid]])
    keys
  })
  for (i in seq_len(nrow(downloads))) {
    earlier <- records[[i]]
    if (!length(earlier)) next
    for (j in which(downloads$download_date > downloads$download_date[i])) {
      if (length(provenance_align(earlier, records[[j]])) == length(earlier)) {
        matches[i] <- downloads$file[j]
        break
      }
    }
  }
  matches
}

provenance_cache_export <- function(state, file_id) {
  file <- state$inventory[match(file_id, state$inventory$file_id), ]
  cache_key <- if (is.na(file$sha256)) file$file_id else file$sha256
  cache <- file.path(state$cache_dir, paste0("csv_", state$version, "_", cache_key, ".rds"))
  cached <- if (file.exists(cache)) tryCatch(readRDS(cache), error = function(e) NULL) else NULL
  if (!is.null(cached)) return(cached)
  parsed <- tryCatch(provenance_read_export(file$path), error = function(e) list(
    rows = tibble::tibble(), empty = FALSE, blank_lines = NA_integer_, marker_rows = NA_integer_,
    nonblank_hash = "", invalid_rows = NA_integer_, ambiguous_rows = NA_integer_, problem = conditionMessage(e)))
  saveRDS(parsed, cache, compress = FALSE)
  parsed
}

provenance_cache_packets <- function(state, file_id) {
  file <- state$inventory[match(file_id, state$inventory$file_id), ]
  cache <- file.path(state$cache_dir, paste0("raw_", state$version, "_", file$sha256, ".rds"))
  if (identical(state$raw_cache_id, file_id)) return(state$raw_cache)
  cached <- if (file.exists(cache)) tryCatch(readRDS(cache), error = function(e) NULL) else NULL
  if (!is.null(cached)) value <- cached else {
    value <- tryCatch({
      source <- provenance_read_packets(file$path)
      issue <- if (isFALSE(source$representations_agree)) "Binary packet copies disagree" else
        if (!is.na(source$repeated_binary_addresses) && source$repeated_binary_addresses > 0L) "Repeated binary addresses require review" else
        if (source$ignored_data_lines > 0L) "Measurement packets outside supported framing" else ""
      list(rows = provenance_decode_packets(source), problem = issue)
    }, error = function(e) list(rows = tibble::tibble(), problem = conditionMessage(e)))
    saveRDS(value, cache, compress = FALSE)
  }
  state$raw_cache_id <- file_id
  state$raw_cache <- value
  value
}

provenance_header_index <- function(files) {
  dplyr::bind_rows(lapply(seq_len(nrow(files)), function(i) {
    file <- files[i, ]
    tryCatch({
      bytes <- readBin(file$path, "raw", n = file$bytes)
      bytes[bytes == as.raw(0) | bytes > as.raw(127)] <- as.raw(63)
      lines <- strsplit(rawToChar(bytes), "\n", fixed = TRUE)[[1]]
      pattern <- "@E=\\$[0-9A-Fa-f]+;&;&[^#\\r\\n]*#([0-9]{8})(?![0-9])"
      hit_rows <- grep(pattern, lines, perl = TRUE)
      hits <- stringr::str_match_all(lines[hit_rows], pattern)
      sns <- as.character(unlist(lapply(hits, function(x) x[, 2]), use.names = FALSE))
      tibble::tibble(file_id = file$file_id, downloaded_sns = paste(unique(sns), collapse = " | "),
        header_rows = paste(rep(hit_rows, vapply(hits, nrow, integer(1))), collapse = " | "),
        header_problem = "")
    }, error = function(e) tibble::tibble(file_id = file$file_id, downloaded_sns = "", header_rows = "", header_problem = conditionMessage(e)))
  }))
}

provenance_check_direct <- function(state, file, parsed) {
  result <- tibble::tibble(file_id = file$file_id, identity = "unconfirmed", accepted_sn = NA_character_,
    observed_sns = "", reason = "No complete CSV-to-download match", direct_file_id = "",
    direct_block = NA_integer_, saved_records = nrow(parsed$rows), extra_raw_records = NA_integer_,
    timezone_differences = NA_integer_)
  empty <- tibble::tibble()
  if (is.na(file$sha256)) {
    result$reason <- paste("Source fingerprint unavailable:", file$hash_problem)
    return(list(identity = result, matches = empty, examples = empty, attempts = empty))
  }
  if (is.na(file$filename_sn) || is.na(file$download_date)) {
    result$reason <- "Filename has no valid sensor number or download date"
    return(list(identity = result, matches = empty, examples = empty, attempts = empty))
  }
  if (nzchar(parsed$problem) || parsed$invalid_rows > 0L || parsed$empty) {
    result$reason <- if (parsed$empty) "Empty export" else if (nzchar(parsed$problem)) parsed$problem else "Records require review"
    return(list(identity = result, matches = empty, examples = empty, attempts = empty))
  }
  raw <- state$raw_index[!is.na(state$raw_index$sha256), ]
  same_stem <- tolower(sub("^(command|binary)_", "data_", raw$file)) == tolower(file$file)
  same_family <- !is.na(raw$filename_sn) & raw$filename_sn == file$filename_sn & raw$download_date == file$download_date
  mentions <- !is.na(file$filename_sn) & grepl(file$filename_sn, raw$downloaded_sns, fixed = TRUE)
  same_date <- !is.na(raw$download_date) & raw$download_date == file$download_date
  same_sensor <- !is.na(raw$filename_sn) & raw$filename_sn == file$filename_sn
  primary <- same_stem | same_family
  primary[is.na(primary)] <- FALSE
  # Use the supplied download first. Older histories are a later, reviewed check.
  relevant <- if (any(primary)) primary else if (any(same_sensor)) same_sensor else
    if (any(same_date & mentions, na.rm = TRUE)) same_date & mentions else mentions
  relevant[is.na(relevant)] <- FALSE
  raw <- raw[relevant, ]
  if (!nrow(raw)) { result$reason <- "No relevant command or binary evidence"; return(list(identity = result, matches = empty, examples = empty, attempts = empty)) }
  raw$priority <- ifelse(tolower(sub("^(command|binary)_", "data_", raw$file)) == tolower(file$file), 0L,
    ifelse(raw$filename_sn == file$filename_sn & raw$download_date == file$download_date, 1L,
      ifelse(raw$download_date == file$download_date & grepl(file$filename_sn, raw$downloaded_sns, fixed = TRUE), 2L,
        ifelse(grepl(file$filename_sn, raw$downloaded_sns, fixed = TRUE), 3L, 4L))))
  raw$priority[is.na(raw$priority)] <- 5L
  raw <- raw[order(raw$priority, raw$kind != "binary", raw$file), ]
  matches <- examples <- attempts <- list()
  for (i in seq_len(nrow(raw))) {
    source <- provenance_cache_packets(state, raw$file_id[i])
    if (nzchar(source$problem) || !nrow(source$rows)) {
      attempts[[length(attempts) + 1L]] <- tibble::tibble(file_id = file$file_id, evidence_id = raw$file_id[i],
        reason = if (nzchar(source$problem)) source$problem else "No measurement packets")
      next
    }
    matches_before <- length(matches)
    blocks <- split(seq_len(nrow(source$rows)), source$rows$block)
    blocks <- blocks[lengths(blocks) >= nrow(parsed$rows)]
    for (indices in blocks) {
      if (any(nzchar(source$rows$decode_issue[indices]))) next
      rows <- source$rows[indices, ]
      block <- rows$block[1L]
      codes <- provenance_comparison_codes(parsed$rows, rows)
      positions <- provenance_align(codes$a, codes$b)
      if (length(positions) != nrow(parsed$rows)) next
      sn <- unique(rows$sn[positions])
      connected <- unique(stats::na.omit(rows$preceding_tag_sn[positions]))
      conflict <- length(connected) > 0L && any(connected != sn)
      tz_difference <- sum(rows$tz[positions] != parsed$rows$tz, na.rm = TRUE)
      matches[[length(matches) + 1L]] <- tibble::tibble(file_id = file$file_id, evidence_id = raw$file_id[i],
        block = block, recorded_sn = sn, connection_sns = paste(connected, collapse = " | "),
        connection_conflict = conflict, header_rows = paste(unique(rows$header_row[positions]), collapse = " | "),
        saved_records = length(positions), downloaded_records = nrow(rows), extra_raw_records = nrow(rows) - length(positions),
        timezone_differences = tz_difference, ambiguous_clock = parsed$ambiguous_rows > 0L)
      chosen <- unique(c(1L, ceiling(length(positions) / 2), length(positions)))
      examples[[length(examples) + 1L]] <- tibble::tibble(file_id = file$file_id, evidence_id = raw$file_id[i],
        recorded_sn = sn, block = block, csv_source_row = parsed$rows$source_row[chosen],
        raw_source_row = rows$source_row[positions[chosen]], raw_source_char = rows$source_char[positions[chosen]],
        header_row = rows$header_row[positions[chosen]], datetime = parsed$rows$datetime[chosen],
        temp = parsed$rows$temp[chosen], um = parsed$rows$um[chosen], packet = rows$token[positions[chosen]])
    }
    if (length(matches) == matches_before) {
      issues <- unique(source$rows$decode_issue[nzchar(source$rows$decode_issue)])
      attempts[[length(attempts) + 1L]] <- tibble::tibble(
        file_id = file$file_id, evidence_id = raw$file_id[i],
        reason = paste(c("No complete ordered match in a supported single-sensor block", issues), collapse = "; "))
    }
    found <- dplyr::bind_rows(matches)
    # A complete primary match already determines confirmation or the review case.
    if (nrow(found) && (raw$priority[i] <= 1L || any(found$recorded_sn == file$filename_sn))) break
  }
  found <- dplyr::bind_rows(matches)
  if (nrow(found)) {
    sns <- unique(found$recorded_sn)
    result$observed_sns <- paste(sns, collapse = " | ")
    result$direct_file_id <- found$evidence_id[1]
    result$direct_block <- found$block[1]
    result$extra_raw_records <- found$extra_raw_records[1]
    result$timezone_differences <- found$timezone_differences[1]
    if (length(sns) != 1L) result$reason <- "Complete matches under several recorded sensor identities" else
      if (any(found$connection_conflict)) result$reason <- "Complete content match; connection and downloaded sensor identifiers conflict" else
      if (any(found$ambiguous_clock)) result$reason <- "Complete match under the DMY convention; ambiguous dates require review" else
      if (is.na(file$filename_sn) || sns != file$filename_sn) {
        result$identity <- "mismatch"
        result$reason <- "Complete content match under a different recorded sensor identity"
      } else {
        result$identity <- "direct_verified"
        result$accepted_sn <- sns
        result$reason <- "Every saved reading matched a consistent downloaded history in order"
      }
  }
  list(identity = result, matches = found, examples = dplyr::bind_rows(examples), attempts = dplyr::bind_rows(attempts))
}

provenance_compare_pair <- function(state, a, b) {
  x <- provenance_cache_export(state, a$file_id)
  y <- provenance_cache_export(state, b$file_id)
  relation <- tibble::tibble(file_a = a$file_id, file_b = b$file_id,
    finding = "Unexplained", a_in_b = FALSE, b_in_a = FALSE, a_prefix = FALSE, b_prefix = FALSE,
    skip_reason = "")
  if (!is.na(a$sha256) && !is.na(b$sha256) && a$sha256 == b$sha256) {
    relation$finding <- "Exact copy"; relation$a_in_b <- relation$b_in_a <- TRUE
  } else if (nzchar(x$nonblank_hash) && identical(x$nonblank_hash, y$nonblank_hash)) {
    relation$finding <- "Same nonblank lines; padding or line endings differ"
    relation$a_in_b <- relation$b_in_a <- TRUE
  } else if (nzchar(x$problem) || nzchar(y$problem) || x$invalid_rows > 0L || y$invalid_rows > 0L || x$empty || y$empty) {
    relation$skip_reason <- "Empty, unreadable, or malformed input"
  } else {
    codes <- provenance_comparison_codes(x$rows, y$rows, full_record = TRUE)
    ka <- codes$a
    kb <- codes$b
    relation$a_in_b <- length(ka) <= length(kb) && length(provenance_align(ka, kb)) == length(ka)
    relation$b_in_a <- length(kb) <= length(ka) && length(provenance_align(kb, ka)) == length(kb)
    relation$a_prefix <- length(ka) <= length(kb) && identical(ka, head(kb, length(ka)))
    relation$b_prefix <- length(kb) <= length(ka) && identical(kb, head(ka, length(kb)))
    relation$finding <- if (relation$a_in_b && relation$b_in_a) "Same records and occurrences, ignoring index" else
      if (relation$a_prefix) "A is a prefix of B, ignoring index" else
      if (relation$b_prefix) "B is a prefix of A, ignoring index" else
      if (relation$a_in_b) "A is an ordered subset of B, ignoring index" else
      if (relation$b_in_a) "B is an ordered subset of A, ignoring index" else "Neither file fully contains the other"
    if ((x$ambiguous_rows > 0L || y$ambiguous_rows > 0L) && any(c(relation$a_in_b, relation$b_in_a))) {
      alternative <- provenance_comparison_codes(x$rows, y$rows, full_record = TRUE, mdy = TRUE)
      ma <- alternative$a
      mb <- alternative$b
      alternatives_agree <- relation$a_in_b == (length(ma) <= length(mb) && length(provenance_align(ma, mb)) == length(ma)) &&
        relation$b_in_a == (length(mb) <= length(ma) && length(provenance_align(mb, ma)) == length(mb))
      if (!alternatives_agree) {
        relation$a_in_b <- relation$b_in_a <- FALSE
        relation$skip_reason <- "Containment depends on ambiguous date interpretation"
      }
    }
  }
  relation
}

provenance_group_key <- function(sn, date, file_id) {
  ifelse(is.na(sn) | is.na(date), paste0("unparsed:", file_id), paste(sn, as.character(date), sep = ":"))
}

provenance_apply_decisions <- function(result) {
  files <- result$base_files
  conflicts <- if (nrow(result$matches)) result$matches |>
    dplyr::group_by(file_id) |>
    dplyr::summarise(conflict = any(connection_conflict) || dplyr::n_distinct(recorded_sn) > 1L ||
      any(recorded_sn != files$filename_sn[match(file_id, files$file_id)]), .groups = "drop") else
    tibble::tibble(file_id = character(), conflict = logical())
  files$identity_hold <- files$identity == "mismatch" | files$file_id %in% conflicts$file_id[conflicts$conflict]
  if (nrow(result$history)) {
    supported <- result$history$file_id[result$history$target_in_reference & !nzchar(result$history$skip_reason)]
    at <- files$file_id %in% supported & files$identity == "unconfirmed" & !files$identity_hold
    files$identity[at] <- "history_supported"
    files$accepted_sn[at] <- files$filename_sn[at]
    files$reason[at] <- "Every saved reading is contained in a positively confirmed same-sensor export from another date"
  }
  files$review_selected <- FALSE
  files$review_excluded <- FALSE
  files$review_reason <- ""
  decisions <- result$decisions
  if (nrow(decisions)) for (i in seq_len(nrow(decisions))) {
    decision <- decisions[i, ]
    if (decision$signature != result$signature) next
    at <- match(decision$file_id, files$file_id)
    if (is.na(at)) next
    if (decision$action == "identity") {
      if (!is.na(files$accepted_sn[at]) && files$accepted_sn[at] != decision$accepted_sn) files$review_selected[at] <- FALSE
      files$accepted_sn[at] <- decision$accepted_sn
      files$identity[at] <- "reviewed_identity"
      files$identity_hold[at] <- FALSE
      files$review_reason[at] <- decision$reason
    }
    if (decision$action == "select") {
      labels <- dplyr::coalesce(files$accepted_sn, files$filename_sn)
      same_group <- labels == labels[at] & files$download_date == files$download_date[at]
      same_group[is.na(same_group)] <- FALSE
      files$review_selected[same_group] <- FALSE
      files$review_selected[at] <- TRUE; files$review_reason[at] <- decision$reason
    }
    if (decision$action == "exclude") { files$review_excluded[at] <- TRUE; files$review_selected[at] <- FALSE; files$review_reason[at] <- decision$reason }
  }
  files$group_sn <- dplyr::coalesce(files$accepted_sn, files$filename_sn)
  files$group <- provenance_group_key(files$group_sn, files$download_date, files$file_id)
  files$eligible <- if (is.null(result$output_sns)) TRUE else files$group_sn %in% result$output_sns | is.na(files$group_sn)
  files$disposition <- ifelse(!files$eligible, "outside_output_scope", ifelse(files$empty, "empty", ifelse(files$review_excluded, "excluded_review", "needs_review")))
  files$explained_by <- ""
  files$selection_reason <- ifelse(files$empty, "Empty export", ifelse(files$review_excluded, files$review_reason, files$reason))
  groups <- list()
  for (key in unique(files$group[files$eligible])) {
    indices <- which(files$group == key & files$eligible)
    active <- indices[!files$empty[indices] & !files$review_excluded[indices]]
    if (length(active) > 1L) {
      hashes <- vapply(active, function(at) provenance_cache_export(result$state, files$file_id[at])$nonblank_hash, character(1))
      for (copies in split(active[nzchar(hashes)], hashes[nzchar(hashes)])) {
        if (length(copies) < 2L) next
        representative <- copies[order(!files$review_selected[copies], is.na(files$accepted_sn[copies]),
          files$identity[copies] != "direct_verified", files$suffix[copies], files$copy_number[copies], files$file[copies])[1L]]
        duplicates <- setdiff(copies, representative)
        files$disposition[duplicates] <- "redundant"
        files$explained_by[duplicates] <- files$file_id[representative]
        files$selection_reason[duplicates] <- paste(ifelse(files$sha256[duplicates] == files$sha256[representative],
          "Exact copy of", "Same nonblank lines as; padding or line endings differ from"), files$file[representative])
        for (other in duplicates) {
          pair_key <- paste(sort(files$file_id[c(representative, other)]), collapse = "|")
          if (!exists(pair_key, envir = result$state$pairs, inherits = FALSE)) assign(pair_key,
            provenance_compare_pair(result$state, files[representative, ], files[other, ]), envir = result$state$pairs)
        }
        active <- setdiff(active, duplicates)
      }
    }
    chosen <- NA_integer_
    method <- "Unresolved"
    if (!length(active)) method <- "Explained without an output file" else {
      usable <- !files$identity_hold[active] & !is.na(files$group_sn[active])
      ready <- usable & files$invalid_rows[active] == 0L & !nzchar(files$read_problem[active]) & !is.na(files$download_date[active])
      overridden <- which(files$review_selected[active] & usable)
      explanations <- character()
      if (length(overridden) == 1L) { chosen <- active[overridden]; method <- "Reviewed whole-file choice" } else if (length(overridden) > 1L) {
        method <- "Conflicting reviewed selections"
      } else {
        # Size only schedules a proof attempt; it never establishes reliability.
        order_at <- order(-files$records[active], !ready, files$identity[active] != "direct_verified",
                          files$suffix[active], files$file[active])
        candidate_at <- order_at[1L]
        candidate <- active[candidate_at]
        others <- setdiff(active, candidate)
        others <- others[order(-files$records[others], files$file[others])]
        covers <- TRUE
        for (other in others) {
          pair_key <- paste(sort(files$file_id[c(candidate, other)]), collapse = "|")
          if (exists(pair_key, envir = result$state$pairs, inherits = FALSE)) pair <- get(pair_key, envir = result$state$pairs) else {
            pair <- provenance_compare_pair(result$state, files[candidate, ], files[other, ])
            assign(pair_key, pair, envir = result$state$pairs)
          }
          other_is_a <- pair$file_a == files$file_id[other]
          contained <- if (other_is_a) pair$a_in_b else pair$b_in_a
          prefix <- if (other_is_a) pair$a_prefix else pair$b_prefix
          if (!contained) { covers <- FALSE; break }
          explanation <- if (pair$finding == "Exact copy") "Exact copy of" else
            if (startsWith(pair$finding, "Same nonblank")) "Same nonblank lines as; padding or line endings differ from" else
            if (pair$a_in_b && pair$b_in_a) "Same records and occurrences, ignoring index, as" else
            if (prefix) "Prefix fully contained in" else "Ordered partial record fully contained in"
          explanations[files$file_id[other]] <- paste(explanation, files$file[candidate])
        }
        if (isTRUE(ready[candidate_at]) && covers) {
          chosen <- candidate
          method <- if (length(active) == 1L) "One available export; identity basis reported separately" else "File accounts for every alternative; identity basis reported separately"
        } else {
          method <- if (covers) "Content is accounted for; identity conflict or input records require review" else
            "No file has been shown to account for every alternative"
        }
      }
      if (!is.na(chosen)) {
        files$disposition[chosen] <- "selected"
        files$selection_reason[chosen] <- method
        others <- setdiff(active, chosen)
        files$disposition[others] <- if (length(overridden) == 1L) "excluded_review" else "redundant"
        files$explained_by[others] <- files$file_id[chosen]
        files$selection_reason[others] <- if (length(overridden) == 1L) paste("Reviewed whole-file choice:", files$review_reason[chosen]) else
          unname(explanations[files$file_id[others]])
      }
    }
    chosen_id <- if (is.na(chosen)) "" else files$file_id[chosen]
    chosen_name <- if (is.na(chosen)) "" else files$file[chosen]
    groups[[length(groups) + 1L]] <- tibble::tibble(group = key, serial = files$group_sn[indices[1]],
      download_date = files$download_date[indices[1]], files = length(indices),
      selected_file_id = chosen_id, selected_file = chosen_name,
      status = if (!length(active)) "no_output" else if (!is.na(chosen)) "resolved" else "needs_review", reason = method)
  }
  result$files <- files
  result$groups <- if (length(groups)) dplyr::bind_rows(groups) else tibble::tibble(
    group = character(), serial = character(), download_date = as.Date(character()), files = integer(),
    selected_file_id = character(), selected_file = character(), status = character(), reason = character())
  pair_keys <- ls(result$state$pairs, all.names = TRUE)
  result$relations <- dplyr::distinct(dplyr::bind_rows(lapply(pair_keys, get, envir = result$state$pairs)))
  result$stale_reviews <- decisions[decisions$signature != result$signature, ]
  result
}

provenance_compare_history <- function(target, reference) {
  a <- target$rows; b <- reference$rows
  result <- tibble::tibble(target_records = nrow(a), reference_records = nrow(b),
    target_in_reference = FALSE, reference_in_target = FALSE, skip_reason = "")
  if (nzchar(target$problem) || nzchar(reference$problem) || target$invalid_rows > 0L || reference$invalid_rows > 0L || !nrow(a) || !nrow(b)) {
    result$skip_reason <- "Empty, unreadable, or malformed input"; return(result)
  }
  codes <- provenance_comparison_codes(a, b)
  result$target_in_reference <- nrow(a) <= nrow(b) && length(provenance_align(codes$a, codes$b)) == nrow(a)
  result$reference_in_target <- nrow(b) <= nrow(a) && length(provenance_align(codes$b, codes$a)) == nrow(b)
  result
}

provenance_history <- function(result) {
  files <- result$files
  targets <- files[files$eligible & files$identity == "unconfirmed" & !files$identity_hold & !files$empty &
    !files$disposition %in% c("redundant", "excluded_review"), ]
  references <- files[files$identity %in% c("direct_verified", "reviewed_identity") & !files$identity_hold & !files$empty, ]
  comparisons <- list()
  notes <- rep("Skipped: identity confirmed, conflicting, empty, outside output scope, or redundant", nrow(files))
  for (i in seq_len(nrow(targets))) {
    target <- targets[i, ]
    parsed <- provenance_cache_export(result$state, target$file_id)
    target_at <- match(target$file_id, files$file_id)
    if (nzchar(parsed$problem) || parsed$invalid_rows > 0L || is.na(target$filename_sn)) {
      notes[target_at] <- "Skipped: unreadable records or unparsed filename"; next
    }
    candidates <- references[references$accepted_sn == target$filename_sn & !is.na(references$download_date) &
      references$download_date != target$download_date, ]
    notes[target_at] <- if (nrow(candidates)) paste("Checked ordered containment against", nrow(candidates), "positively confirmed same-sensor exports from other dates") else
      "No positively confirmed same-sensor export from another date; identity remains unconfirmed without a review hold"
    for (j in seq_len(nrow(candidates))) {
      ref <- candidates[j, ]
      reference <- provenance_cache_export(result$state, ref$file_id)
      comparisons[[length(comparisons) + 1L]] <- dplyr::bind_cols(tibble::tibble(
        file_id = target$file_id, reference_id = ref$file_id, reference_sn = ref$accepted_sn,
        reference_identity_basis = ref$identity), provenance_compare_history(parsed, reference))
    }
    if (isTRUE(result$progress)) cat("History: ", i, "/", nrow(targets), " unexplained files assessed\n", sep = "")
  }
  result$history <- dplyr::bind_rows(comparisons)
  result$history_examples <- tibble::tibble()
  result$base_files$history_note <- notes
  if (isTRUE(result$progress)) provenance_counts("Other-date comparisons", files_checked = length(unique(result$history$file_id)),
    files_skipped = nrow(files) - length(unique(result$history$file_id)), reference_files = length(unique(result$history$reference_id)))
  result
}

provenance_empty_decisions <- function() tibble::tibble(signature = character(), file_id = character(),
  action = character(), accepted_sn = character(), reason = character(), reviewed_at = character())

inventory_file_provenance <- function(data_dirs, evidence_dirs = character(),
                                    output_sns = NULL, review_path = NULL, cache_dir = tempfile("provenance-cache-"),
                                    progress = TRUE) {
  needed <- c("digest", "dplyr", "tibble", "stringr", "lubridate")
  missing <- needed[!vapply(needed, requireNamespace, logical(1), quietly = TRUE)]
  if (length(missing)) stop("Install required packages: ", paste(missing, collapse = ", "))
  dir.create(cache_dir, recursive = TRUE, showWarnings = FALSE)
  # Extra supporting files provide evidence; only input exports are output candidates.
  inventory <- dplyr::bind_rows(provenance_inventory(data_dirs, "input"),
    if (length(evidence_dirs)) provenance_inventory(evidence_dirs, "evidence")) |>
    dplyr::distinct(path, .keep_all = TRUE)
  inputs <- inventory[inventory$kind == "data" & inventory$role == "input", ]
  if (!nrow(inputs)) stop("No data_ CSV exports found in the input folders.")
  if (progress) {
    provenance_counts("Inventory", input_data_files = nrow(inputs),
      supporting_files = sum(inventory$kind != "data"))
    if (length(evidence_dirs)) provenance_counts("Extra evidence folders",
      data_exports = sum(inventory$kind == "data" & inventory$role == "evidence"))
  }
  version <- substr(provenance_text_hash(list(body(provenance_read_export), body(provenance_read_packets),
    body(provenance_decode_packets))), 1, 12)
  identity_version <- provenance_text_hash(list(version, body(provenance_keys), body(provenance_check_direct)))
  policy_version <- provenance_text_hash(list(body(provenance_keys), body(provenance_check_direct), body(provenance_comparison_codes),
    body(provenance_compare_pair), body(provenance_compare_history), body(provenance_apply_decisions), body(provenance_history)))
  signature <- provenance_text_hash(list(inventory[c("path", "sha256", "bytes", "modified", "role")], output_sns, version, policy_version))
  state <- new.env(parent = emptyenv())
  state$inventory <- inventory; state$cache_dir <- cache_dir; state$version <- version
  state$pairs <- new.env(parent = emptyenv()); state$raw_cache_id <- ""; state$raw_cache <- NULL
  state$source_info <- file.info(inventory$path)[c("size", "mtime")]
  raw_files <- inventory[inventory$kind %in% c("command", "binary"), ]
  state$raw_index <- if (nrow(raw_files)) dplyr::left_join(raw_files, provenance_header_index(raw_files), by = "file_id") else
    dplyr::mutate(raw_files, downloaded_sns = character(), header_rows = character(), header_problem = character())
  evidence_signature <- provenance_text_hash(state$raw_index[c("file_id", "sha256", "downloaded_sns")])
  state$identity_version <- identity_version
  state$evidence_signature <- evidence_signature
  decisions <- provenance_empty_decisions()
  if (!is.null(review_path) && file.exists(review_path)) {
    saved <- readRDS(review_path)
    if (!is.data.frame(saved) || !all(names(decisions) %in% names(saved))) stop("Unrecognized R review file: ", review_path)
    decisions <- saved
  }
  result <- list(base_files = inputs, state = state, inventory = inventory, output_sns = output_sns,
    signature = signature, review_path = review_path, decisions = decisions,
    source_roots = unique(normalizePath(c(data_dirs, evidence_dirs), winslash = "/", mustWork = TRUE)),
    stale_reviews = decisions[decisions$signature != signature, ],
    matches = tibble::tibble(), examples = tibble::tibble(),
    attempts = tibble::tibble(), history = tibble::tibble(), progress = progress,
    stages = "inventory")
  result
}

check_file_provenance_identity <- function(result) {
  state <- result$state
  inputs <- result$inventory[result$inventory$kind == "data" & result$inventory$role == "input", ]
  cache_dir <- state$cache_dir
  identity_version <- state$identity_version
  evidence_signature <- state$evidence_signature
  progress <- result$progress
  summaries <- identities <- matches <- examples <- attempts <- list()
  cached_identities <- 0L
  for (i in seq_len(nrow(inputs))) {
    file_started <- proc.time()[[3]]
    file <- inputs[i, ]
    parsed <- provenance_cache_export(state, file$file_id)
    summaries[[i]] <- tibble::tibble(file_id = file$file_id, empty = parsed$empty,
      records = nrow(parsed$rows), blank_lines = parsed$blank_lines, invalid_rows = parsed$invalid_rows,
      ambiguous_rows = parsed$ambiguous_rows, read_problem = parsed$problem)
    identity_cache <- file.path(cache_dir, paste0("identity_", provenance_text_hash(list(
      file$file_id, file$sha256, file$filename_sn, file$download_date, evidence_signature, identity_version)), ".rds"))
    direct <- if (file.exists(identity_cache)) tryCatch(readRDS(identity_cache), error = function(e) NULL) else NULL
    if (is.null(direct)) {
      direct <- provenance_check_direct(state, file, parsed)
      saveRDS(direct, identity_cache)
    } else cached_identities <- cached_identities + 1L
    identities[[i]] <- direct$identity; matches[[i]] <- direct$matches
    examples[[i]] <- direct$examples; attempts[[i]] <- direct$attempts
    if (progress) cat("Identity: ", i, "/", nrow(inputs), " files; ", file$file, " = ", direct$identity$identity,
      "; ", round(proc.time()[[3]] - file_started, 2), " s\n", sep = "")
  }
  files <- inputs |>
    dplyr::left_join(dplyr::bind_rows(summaries), by = "file_id") |>
    dplyr::left_join(dplyr::bind_rows(identities), by = "file_id")
  if (progress) provenance_counts("Direct identity", files_checked = sum(!files$empty), empty_files_skipped = sum(files$empty),
    verified_files = sum(files$identity == "direct_verified"), mismatched_files = sum(files$identity == "mismatch"),
    unconfirmed_files = sum(files$identity == "unconfirmed" & !files$empty), unchanged_cached_files = cached_identities)
  result$base_files <- result$files <- files
  result$matches <- dplyr::bind_rows(matches)
  result$examples <- dplyr::bind_rows(examples)
  result$attempts <- dplyr::bind_rows(attempts)
  result$history <- result$history_examples <- tibble::tibble()
  result$stages <- c("inventory", "identity")
  result
}

inspect_file_provenance <- function(data_dirs, evidence_dirs = character(),
                                    output_sns = NULL, review_path = NULL, cache_dir = tempfile("provenance-cache-"),
                                    progress = TRUE) {
  result <- inventory_file_provenance(data_dirs, evidence_dirs,
    output_sns, review_path, cache_dir, progress)
  result <- check_file_provenance_identity(result)
  result$stages <- c(result$stages, "containment")
  result <- provenance_apply_decisions(result)
  if (progress) {
    provenance_counts("Same-date content", files_in_groups = sum(result$files$eligible),
      redundant_files = sum(result$files$disposition == "redundant"), singleton_files = sum(result$groups$files == 1L))
    cat("Same-date pair comparisons = ", nrow(result$relations), "\n", sep = "")
  }
  result <- provenance_history(result)
  result$stages <- c(result$stages, "history", "selection")
  result <- provenance_apply_decisions(result)
  class(result) <- "file_provenance"
  if (progress) provenance_counts("Selection", selected_files = sum(result$files$disposition == "selected"),
    empty_files = sum(result$files$empty), redundant_files = sum(result$files$disposition == "redundant"),
    reviewed_exclusions = sum(result$files$disposition == "excluded_review"),
    unresolved_files = sum(result$files$disposition == "needs_review"),
    supporting_only_files = sum(result$files$disposition == "outside_output_scope"), stale_review_entries = nrow(result$stale_reviews))
  result
}

review_provenance <- function(result, case_id = NULL) {
  cases <- list()
  files <- result$files
  pending <- files[files$eligible & files$disposition == "needs_review" & files$identity_hold, ]
  for (i in seq_len(nrow(pending))) {
    file <- pending[i, ]
    observed <- strsplit(file$observed_sns, " | ", fixed = TRUE)[[1]]
    proposed <- if (length(observed) == 1L && grepl("^[0-9]{8}$", observed)) observed else NA_character_
    reason <- file$reason
    cases[[length(cases) + 1L]] <- tibble::tibble(case_id = paste0("identity:", file$file_id),
      file_id = file$file_id, file = file$file, action = "identity", suggested_sn = proposed,
      suggested_reason = reason)
  }
  for (key in result$groups$group[result$groups$status == "needs_review"]) {
    candidates <- files[files$group == key & files$eligible & !files$empty & !files$review_excluded & files$disposition != "redundant", ]
    if (nrow(candidates) && all(!candidates$identity_hold)) cases[[length(cases) + 1L]] <- tibble::tibble(
      case_id = paste0("selection:", key), file_id = "", file = paste(candidates$file, collapse = " | "),
      action = "select", suggested_sn = NA_character_, suggested_reason = "Choose one file to keep or exclude all files for this sensor and date. Record the reason for your choice.")
  }
  table <- dplyr::bind_rows(cases)
  if (!nrow(table)) table <- tibble::tibble(case_id = character(), file_id = character(), file = character(),
    action = character(), suggested_sn = character(), suggested_reason = character())
  if (is.null(case_id)) return(table)
  selected <- table[table$case_id == case_id, ]
  if (nrow(selected) != 1L) stop("Select a case_id from review_provenance(result).")
  ids <- if (nzchar(selected$file_id)) selected$file_id else files$file_id[files$group == sub("^selection:", "", case_id)]
  list(case = selected, files = files[files$file_id %in% ids, ],
       identity_review_evidence = if (!is.null(result$identity_review_evidence)) result$identity_review_evidence[result$identity_review_evidence$file_id %in% ids, ] else tibble::tibble(),
       direct_matches = if (nrow(result$matches)) result$matches[result$matches$file_id %in% ids, ] else result$matches,
       examples = if (nrow(result$examples)) result$examples[result$examples$file_id %in% ids, ] else result$examples,
       history = if (nrow(result$history)) result$history[result$history$file_id %in% ids, ] else result$history,
       history_examples = if (!is.null(result$history_examples) && nrow(result$history_examples)) result$history_examples[result$history_examples$file_id %in% ids, ] else result$history_examples,
       relations = if (nrow(result$relations)) result$relations[result$relations$file_a %in% ids | result$relations$file_b %in% ids, ] else result$relations)
}

provenance_record_decision <- function(result, file_id, action, sn, reason) {
  at <- match(file_id, result$files$file_id)
  if (!length(at) || anyNA(at)) stop("Unknown file_id. Use result$files or review_provenance(result).")
  if (action != "exclude" && length(at) != 1L) stop("Choose one file for this action.")
  if (length(reason) != 1L || is.na(reason) || !nzchar(trimws(reason))) stop("Give a short reason for an override.")
  if (action == "identity" && (length(sn) != 1L || is.na(sn) || !grepl("^[0-9]{8}$", sn))) stop("Supply an eight-digit sensor number as text.")
  if (action != "exclude" && is.na(result$files$sha256[at])) stop("Make the source readable and rerun before approving it.")
  if (action == "select" && result$files$identity_hold[at]) stop("Resolve the conflicting identity evidence before selecting the file.")
  provenance_assert_sources(result, hashes = FALSE)
  result$decisions <- dplyr::bind_rows(result$decisions, tibble::tibble(signature = result$signature,
    file_id = file_id, action = action, accepted_sn = sn, reason = reason,
    reviewed_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")))
  result <- provenance_apply_decisions(result)
  if (!is.null(result$review_path)) {
    dir.create(dirname(result$review_path), recursive = TRUE, showWarnings = FALSE)
    # Publish the complete decision table together, including all files in a group exclusion.
    pending <- tempfile("review_", tmpdir = dirname(result$review_path))
    on.exit(unlink(pending), add = TRUE)
    saveRDS(result$decisions, pending)
    fs::file_move(pending, result$review_path)
  }
  result
}

check_provenance_identity <- function(result, file_id, sensor_sn) {
  file <- result$files[match(file_id, result$files$file_id), ]
  if (is.na(file$file_id) || !grepl("^[0-9]{8}$", sensor_sn)) stop("Choose a file_id and proposed eight-digit sensor number.")
  provenance_assert_sources(result, hashes = FALSE)
  target <- provenance_cache_export(result$state, file_id)
  references <- result$files[result$files$identity %in% c("direct_verified", "reviewed_identity") &
    !is.na(result$files$accepted_sn) & result$files$accepted_sn == sensor_sn &
    result$files$download_date != file$download_date & !result$files$empty, ]
  checks <- dplyr::bind_rows(lapply(seq_len(nrow(references)), function(i) {
    reference <- provenance_cache_export(result$state, references$file_id[i])
    shared <- intersect(target$rows$datetime, reference$rows$datetime)
    a <- target; b <- reference
    a$rows <- a$rows[a$rows$datetime %in% shared, ]
    b$rows <- b$rows[b$rows$datetime %in% shared, ]
    overlap <- provenance_compare_history(a, b)
    dplyr::bind_cols(tibble::tibble(reference_file = references$file[i],
      shared_target_records = nrow(a$rows), shared_reference_records = nrow(b$rows),
      shared_target_in_reference = overlap$target_in_reference), provenance_compare_history(target, reference))
  }))
  if (!nrow(checks)) checks <- tibble::tibble(reference_file = NA_character_)
  evidence <- dplyr::bind_cols(tibble::tibble(file_id = file_id, source_file = file$file,
    filename_sn = file$filename_sn, proposed_sn = sensor_sn,
    proposed_output = paste0("data_", sensor_sn, "_", format(file$download_date, "%Y_%m_%d"), ".csv"),
    complete_raw_match = nrow(result$matches) > 0L && any(result$matches$file_id == file_id & result$matches$recorded_sn == sensor_sn)), checks)
  result$identity_review_evidence <- dplyr::bind_rows(result$identity_review_evidence, evidence) |>
    dplyr::distinct()
  result
}

approve_provenance_case <- function(result, case_id) {
  case <- review_provenance(result, case_id)$case
  if (case$action != "identity" || is.na(case$suggested_sn)) stop("No supported suggestion to approve; use a specific review function with a reason.")
  provenance_record_decision(result, case$file_id, "identity", case$suggested_sn, case$suggested_reason)
}
correct_provenance_identity <- function(result, file_id, sensor_sn, reason) provenance_record_decision(result, file_id, "identity", sensor_sn, reason)
choose_provenance_file <- function(result, file_id, reason) provenance_record_decision(result, file_id, "select", NA_character_, reason)
exclude_provenance_file <- function(result, file_id, reason) provenance_record_decision(result, file_id, "exclude", NA_character_, reason)

# Use the same short evidence tables in the knitted report and the interactive review.
provenance_case_tables <- function(evidence) {
  files <- evidence$files
  if (anyDuplicated(files$file)) files$file <- files$path
  tables <- list("Exports" = dplyr::select(files, export = file, readings = records,
    recorded_sensor = observed_sns, reason))
  problems <- files |>
    dplyr::filter(invalid_rows > 0 | nzchar(read_problem)) |>
    dplyr::select(export = file, invalid_rows, read_problem)
  if (nrow(problems)) tables[["Input problems"]] <- problems
  if (evidence$case$action == "identity" && nrow(evidence$direct_matches)) {
    tables[["Download records matching the whole export"]] <- evidence$direct_matches |>
      dplyr::transmute(export = files$file[match(file_id, files$file_id)], recorded_sn,
        connection_sns, saved_records, downloaded_records)
  }
  if (nrow(evidence$relations)) {
    comparisons <- evidence$relations |>
      dplyr::filter(file_a %in% files$file_id, file_b %in% files$file_id) |>
      dplyr::transmute(first_export = files$file[match(file_a, files$file_id)],
        second_export = files$file[match(file_b, files$file_id)], finding, skip_reason)
    if (nrow(comparisons)) tables[["Same-date comparison"]] <- comparisons
  }
  tables
}

# Use the same case descriptions in the notebook and the RStudio menu.
review_case_labels <- function(cases) {
  dplyr::if_else(cases$action == "identity",
    sprintf("Does the sensor serial number in this filename need correcting? %s", cases$file),
    paste("Which file, if any, should we keep for this sensor and date?", cases$file))
}

# Identify the export and the supporting download record before comparing their sensor labels.
show_identity_download <- function(evidence, inventory) {
  file <- evidence$files
  if (is.na(file$filename_sn)) {
    cat(sprintf("\nR could not read a sensor number from the filename %s.\n", file$file))
  } else {
    cat(sprintf("\nThe filename %s identifies sensor %s.\n", file$file, file$filename_sn))
  }
  matches <- evidence$direct_matches
  if (!nrow(matches)) cat(file$reason, "\n", sep = "")
  for (i in seq_len(nrow(matches))) {
    hit <- matches[i, ]
    record <- inventory[match(hit$evidence_id, inventory$file_id), ]
    name <- if (sum(inventory$file == record$file) > 1L) fs::path_rel(record$path, start = here::here()) else record$file
    cat(sprintf("In the %s file %s, all %s readings in this export match readings recorded under sensor %s.\n",
      record$kind, name, format(hit$saved_records, big.mark = ",", trim = TRUE), hit$recorded_sn))
    if (isTRUE(hit$connection_conflict) && isTRUE(hit$recorded_sn == file$filename_sn)) {
      cat(sprintf("The connection tag in that file identifies %s, which is why this export needs review.\n", hit$connection_sns))
    }
    if (isTRUE(hit$ambiguous_clock)) cat("The match depends on interpreting ambiguous dates as day, month, year.\n")
  }
  cat("\n")
}

# Summarize the existing containment checks; the saved evidence keeps one row per reference.
show_identity_check <- function(checks) {
  sensor <- checks$proposed_sn[1]
  cat(sprintf("\nEvidence for sensor %s\n", sensor))
  if (isTRUE(checks$complete_raw_match[1])) {
    cat("A download block under this sensor number contains every reading in the file.\n")
  } else {
    cat("The inspection found no whole-file match in a download block under this sensor number.\n")
  }
  references <- dplyr::filter(checks, !is.na(reference_file))
  if (!nrow(references)) {
    cat("There are no confirmed exports from other dates to compare for this sensor.\n")
  } else {
    compared <- dplyr::filter(references, skip_reason == "")
    skipped <- nrow(references) - nrow(compared)
    if (skipped) cat(sprintf("The history check skipped %d of %d reference exports because of input problems.\n", skipped, nrow(references)))
    if (nrow(compared)) {
      overlap <- dplyr::filter(compared, shared_target_records > 0L)
      cat("\nChecks against confirmed exports from other dates\n")
      if (nrow(overlap)) {
        cat(sprintf("In %d of %d exports with shared timestamps, all this file's readings at those times matched in order.\n",
          sum(overlap$shared_target_in_reference), nrow(overlap)))
      } else cat("The files had no timestamps in common.\n")
      cat(sprintf("%d of %d reference exports contained this entire file.\n", sum(compared$target_in_reference), nrow(compared)))
      cat(sprintf("This file contained %d of those %d reference exports in full.\n", sum(compared$reference_in_target), nrow(compared)))
    }
  }
  cat(sprintf("\nIf you approve, R will group this file with the downloads for sensor %s.\n", sensor))
  cat(sprintf("If selected for output, its copy will be named %s.\n\n", checks$proposed_output[1]))
}

# Mirror the review output to a text file while keeping the RStudio Console interactive.
with_review_transcript <- function(transcript, code) {
  open(transcript, "at")
  on.exit(close(transcript))
  withr::local_options(list(cli.num_colors = 1L))
  withr::with_output_sink(transcript, split = TRUE, {
    cat("\n01a Console review | ", format(Sys.time(), tz = "UTC", usetz = TRUE), "\n", sep = "")
    cat("This review is being saved to ", summary(transcript)$description, "\n\n", sep = "")
    withCallingHandlers(code,
      message = function(m) append_review_text(transcript, conditionMessage(m)),
      warning = function(w) append_review_text(transcript, paste0("Warning: ", conditionMessage(w), "\n")),
      error = function(e) append_review_text(transcript, paste0("Error: ", conditionMessage(e), "\n")),
      interrupt = function(i) append_review_text(transcript, "\nReview interrupted.\n"))
  })
}

# Write Console input directly to the file so the reviewer sees each prompt and reply only once.
append_review_text <- function(transcript, text) {
  flush(transcript)
  record <- file(summary(transcript)$description, open = "at", encoding = "UTF-8")
  on.exit(close(record))
  writeLines(text, record, sep = "")
}

review_answer <- function(prompt, transcript) {
  if (is.null(transcript)) return(readline(prompt))
  append_review_text(transcript, prompt)
  answer <- readline(prompt)
  append_review_text(transcript, paste0(if (nzchar(answer)) answer else "[Enter]", "\n"))
  answer
}

review_menu <- function(choices, title, transcript) {
  if (is.null(transcript)) return(utils::menu(choices, title = title))
  if (!interactive()) stop("Run the review menu in an interactive R session.")
  cat(title, "", paste0(seq_along(choices), ": ", choices), "", sep = "\n")
  repeat {
    answer <- review_answer("Selection: ", transcript)
    at <- match(answer, as.character(0:length(choices))) - 1L
    if (is.na(at)) at <- match(answer, choices)
    if (!is.na(at)) return(at)
    cat("Enter an item from the menu, or 0 to exit.\n")
  }
}

# Resolve the whole sensor/date group before automatic selection runs again.
review_same_date_decision <- function(result, files, transcript = NULL) {
  group_files <- dplyr::filter(files, eligible, !empty, !review_excluded)
  candidates <- dplyr::filter(group_files, disposition != "redundant")
  labels <- if (anyDuplicated(candidates$file)) candidates$path else candidates$file
  exclude <- switch(as.character(nrow(group_files)),
    "1" = "Exclude this file.", "2" = "Exclude both files.", "Exclude all files for this sensor and date.")
  at <- review_menu(c(paste("Keep", labels), exclude),
    "Which file, if any, should we keep for this sensor and date? Enter 0 to leave this case open.", transcript)
  if (at == 0L) return(result)
  keep <- at <= nrow(candidates)
  prompt <- if (keep) paste0("Why keep ", labels[at], "?") else "Why exclude every file for this sensor and date?"
  reason <- trimws(review_answer(paste(prompt, "Type a reason, or press Enter to leave this case open. "), transcript))
  if (!nzchar(reason)) return(result)
  if (keep) return(choose_provenance_file(result, candidates$file_id[at], reason))

  # Include redundant copies so none can become the selected file after exclusion.
  provenance_record_decision(result, group_files$file_id, "exclude", NA_character_, reason)
}

# Offer the actions that apply to the selected case.
review_provenance_decision <- function(result, evidence, transcript = NULL) {
  case <- evidence$case
  if (case$action == "select") return(review_same_date_decision(result, evidence$files, transcript))
  actions <- c("Check the evidence for the sensor serial number in this filename.", "Exclude this file from further use.")
  choice <- review_menu(actions, "Choose an action, or enter 0 to leave this case open.", transcript)
  if (choice == 0L) return(result)

  if (choice == 1L) {
    sensor <- case$suggested_sn
    cat("Any sensor label you approve here applies only to this file, even if other filenames contain the same serial number.\n")
    prompt <- if (is.na(sensor)) {
      "Which sensor should R check for this file? Type its eight-digit number, or press Enter to cancel. "
    } else {
      paste0("Press Enter to check sensor ", sensor, " from the download header, or type another eight-digit number. ")
    }
    entered <- trimws(review_answer(prompt, transcript))
    if (nzchar(entered)) sensor <- entered
    if (is.na(sensor)) return(result)
    cat(sprintf("\nChecking the evidence for sensor %s...\n", sensor))
    result <- check_provenance_identity(result, case$file_id, sensor)
    result$identity_review_evidence |>
      dplyr::filter(file_id == case$file_id, proposed_sn == sensor) |>
      show_identity_check()
    confirm <- paste0("Assign sensor ", sensor, " to this file only.")
    if (review_menu(confirm, paste0("Do you approve sensor ", sensor, " as the serial number for ", case$file,
        "? Enter 0 to leave this case open."), transcript) == 0L) return(result)
    if (identical(sensor, case$suggested_sn)) {
      cat("The inspection gives the following reason for this label.\n", case$suggested_reason, "\n", sep = "")
      reason <- trimws(review_answer("Press Enter to record that reason for this file, or type your own. ", transcript))
      if (!nzchar(reason)) return(approve_provenance_case(result, case$case_id))
    } else {
      reason <- trimws(review_answer("Why should this file use that sensor label? Type a reason, or press Enter to cancel. ", transcript))
      if (!nzchar(reason)) return(result)
    }
    return(correct_provenance_identity(result, case$file_id, sensor, reason))
  }

  at <- review_menu(case$file, "Choose the export to exclude or enter 0 to cancel.", transcript)
  if (at == 0L) return(result)
  reason <- trimws(review_answer(paste0("Reason to exclude ", case$file, " (blank to cancel): "), transcript))
  if (!nzchar(reason)) return(result)
  exclude_provenance_file(result, case$file_id, reason)
}

provenance_assert_sources <- function(result, hashes = TRUE) {
  info <- file.info(result$inventory$path)[c("size", "mtime")]
  if (!identical(info, result$state$source_info)) stop("An input changed or disappeared. Rerun inspection and review.")
  if (hashes) {
    current <- vapply(result$inventory$path, function(path) tryCatch(provenance_hash(path), error = function(e) NA_character_), character(1))
    if (!identical(unname(current), unname(result$inventory$sha256))) stop("Input contents changed. Rerun inspection and review.")
  }
  invisible(TRUE)
}

provenance_markdown_table <- function(table) {
  if (!nrow(table)) return("None.")
  text <- lapply(table, function(x) {
    value <- as.character(x); value[is.na(value)] <- ""
    value <- gsub("|", " / ", value, fixed = TRUE)
    gsub("[\r\n]+", " ", value)
  })
  rows <- do.call(paste, c(text, sep = " | "))
  c(paste0("| ", paste(names(table), collapse = " | "), " |"),
    paste0("| ", paste(rep("---", ncol(table)), collapse = " | "), " |"), paste0("| ", rows, " |"))
}

provenance_ledger_context <- function(result) {
  ledgers <- result$inventory[result$inventory$kind == "ledger", ]
  dplyr::bind_rows(lapply(seq_len(nrow(ledgers)), function(i) {
    rows <- readLines(ledgers$path[i], warn = FALSE)
    fields <- stringr::str_split_fixed(rows, stringr::fixed(";"), 5)
    saved <- stringr::str_extract(gsub('"', "", trimws(fields[, 2]), fixed = TRUE), "[^\\\\/]+$")
    tibble::tibble(ledger_id = ledgers$file_id[i], source_row = seq_along(rows),
      saved_file = saved, save_text = fields[, 1], logged_bytes = fields[, 3], logged_rows = fields[, 4],
      limit = "Save event only; transfer completion and identity are not established")
  }))
}

write_provenance_reports <- function(result, report_dir) {
  dir.create(report_dir, recursive = TRUE, showWarnings = FALSE)
  if (is.null(result$identity_review_evidence)) result$identity_review_evidence <- tibble::tibble()
  tables <- list(file_identity_log = result$files,
    same_date_resolution_log = result$groups, identical_files_log = result$relations,
    empty_files_log = result$files[result$files$empty, ], downloaded_content_matches = result$matches,
    source_row_examples = result$examples, skipped_raw_evidence = result$attempts,
    other_date_comparisons = result$history, other_date_source_examples = result$history_examples,
    review_cases = review_provenance(result), identity_review_evidence = result$identity_review_evidence,
    review_decisions = result$decisions, stale_reviews = result$stale_reviews,
    supporting_file_inventory = result$inventory[result$inventory$kind != "data", ],
    save_ledger_context = provenance_ledger_context(result))
  for (name in names(tables)) {
    table <- tables[[name]]
    if (!ncol(table)) table <- data.frame(note = character())
    utils::write.csv(table, file.path(report_dir, paste0(name, ".csv")), row.names = FALSE, na = "")
  }
  summary <- result$files |>
    dplyr::count(disposition, name = "files")
  text <- c("# File provenance and same-date selection", "", "Source exports remain unchanged. Selections describe the most complete available export, not necessarily the entire sensor record.", "",
    "## File counts", "", provenance_markdown_table(summary), "", "## sensor/date decisions", "",
    provenance_markdown_table(result$groups[c("serial", "download_date", "files", "selected_file", "status", "reason")]), "",
    "## Every input export", "", provenance_markdown_table(result$files[c("file_id", "file", "identity", "accepted_sn", "observed_sns", "disposition", "selection_reason")]), "",
    "## Identity evidence", "", "Identity uses recorded times and measurement values. index and error flags are excluded; timezone-label differences are reported separately.", "")
  if (nrow(result$matches)) {
    matches <- result$matches
    matches$saved_file <- result$files$file[match(matches$file_id, result$files$file_id)]
    matches$download_file <- result$inventory$file[match(matches$evidence_id, result$inventory$file_id)]
    text <- c(text, provenance_markdown_table(matches[c("saved_file", "download_file", "recorded_sn", "connection_sns", "header_rows", "saved_records", "downloaded_records", "extra_raw_records", "timezone_differences")]), "")
  } else text <- c(text, "No complete ordered content matches established.", "")
  if (nrow(result$examples)) {
    examples <- result$examples
    examples$saved_file <- result$files$file[match(examples$file_id, result$files$file_id)]
    examples$download_file <- result$inventory$file[match(examples$evidence_id, result$inventory$file_id)]
    text <- c(text, "### Source-row examples", "", provenance_markdown_table(examples[c("saved_file", "csv_source_row", "download_file", "raw_source_row", "header_row", "datetime", "temp", "um")]), "")
  }
  text <- c(text, "## Copies and shorter exports", "", provenance_markdown_table(result$relations), "",
    "## Other-date evidence", "", "Only positively confirmed same-sensor exports from other dates are references. Ordered containment is checked in both directions using recorded times and measurements. Complete target containment supports its identity; reverse containment confirms only the shared history. Missing confirmation alone does not require review.", "",
    provenance_markdown_table(result$history), "", "### Other-date source-row examples", "",
    provenance_markdown_table(result$history_examples), "", "## Decisions needing review", "",
    provenance_markdown_table(review_provenance(result)), "",
    "For a choice between same-date exports, open the companion `same_date_<sensor>_<date>.html` in this folder. The 01a notebook generates it when displaying the open cases or inspecting a saved case in RStudio. It compares the alternatives and links to the readings and sensor-match tables.", "", "## sensor correction evidence", "",
    "Candidate checks do not approve a correction. Shared-time agreement does not confirm the entire file. Review the evidence in R before correcting the sensor label and copying the file.", "",
    provenance_markdown_table(result$identity_review_evidence), "", "## Limits and skipped checks", "",
    "- Empty and already explained files do not require further history comparisons.",
    "- Missing or unsupported evidence remains unconfirmed; no largest-file or disagreement-score fallback is used.",
    "- Save times describe save events, not proof of transfer completion or interruption.",
    "- error flags are not interpreted or filtered. Repeated source rows remain present.",
    "- CSV tables contain the full results used to write this report; review is performed in R.", "")
  writeLines(text, file.path(report_dir, "file_provenance_report.md"), useBytes = TRUE)
  invisible(file.path(report_dir, "file_provenance_report.md"))
}

write_provenance_outputs <- function(result, resolved_dir, report_dir, progress = TRUE) {
  absolute_output <- if (grepl("^([A-Za-z]:|/|\\\\)", resolved_dir)) resolved_dir else file.path(getwd(), resolved_dir)
  absolute_output <- gsub("\\\\", "/", absolute_output)
  inside_source <- vapply(result$source_roots, function(root) {
    tolower(absolute_output) == tolower(root) || startsWith(tolower(absolute_output), paste0(tolower(root), "/"))
  }, logical(1))
  if (any(inside_source)) stop("The resolved output folder must be outside every source folder.")
  # Invalidate first, including when input checking or copying fails.
  dir.create(resolved_dir, recursive = TRUE, showWarnings = FALSE)
  manifest_path <- file.path(resolved_dir, "resolved_file_manifest.csv")
  manifest <- data.frame(file = character(), serial = character(), download_date = as.Date(character()))
  utils::write.csv(manifest, manifest_path, row.names = FALSE)
  provenance_assert_sources(result)
  selected <- result$files[result$files$disposition == "selected", ]
  if (anyDuplicated(paste(selected$group_sn, selected$download_date))) stop("More than one selected file per sensor/date.")
  copies <- list()
  for (i in seq_len(nrow(selected))) {
    file <- selected[i, ]
    output_file <- paste0("data_", file$group_sn, "_", format(file$download_date, "%Y_%m_%d"), ".csv")
    output_path <- file.path(resolved_dir, output_file)
    source_path <- normalizePath(file$path, winslash = "/", mustWork = TRUE)
    if (tolower(source_path) == tolower(normalizePath(output_path, winslash = "/", mustWork = FALSE))) stop("Output would overwrite a source export.")
    if (!file.copy(source_path, output_path, overwrite = TRUE, copy.date = TRUE)) stop("Could not copy ", file$file)
    if (provenance_hash(output_path) != file$sha256) stop("Copied contents differ: ", output_file)
    copies[[i]] <- tibble::as_tibble(data.frame(file = output_file, serial = file$group_sn, download_date = file$download_date,
      source_file_id = file$file_id, source_file = file$file, source_path = file$path, sha256 = file$sha256))
  }
  copied <- dplyr::bind_rows(copies)
  dir.create(report_dir, recursive = TRUE, showWarnings = FALSE)
  utils::write.csv(if (ncol(copied)) copied else manifest, file.path(report_dir, "selected_file_copies.csv"), row.names = FALSE)
  write_provenance_reports(result, report_dir)
  complete <- !any(result$groups$status == "needs_review")
  if (complete && nrow(copied)) {
    manifest <- as.data.frame(copied[c("file", "serial", "download_date")])
    utils::write.csv(manifest, manifest_path, row.names = FALSE)
  }
  if (progress) provenance_counts("Output", copied_files = nrow(copied), unresolved_groups = sum(result$groups$status == "needs_review"),
    files_in_completed_manifest = nrow(manifest))
  invisible(list(complete = complete, manifest = manifest, copied = copied,
    report = file.path(report_dir, "file_provenance_report.md")))
}

# Save the review and explain whether the next stage has a usable list of files.
save_provenance_handoff <- function(result, resolved_dir, report_dir) {
  output <- write_provenance_outputs(result, resolved_dir, report_dir, progress = FALSE)
  saveRDS(result, file.path(report_dir, "inspection_result.rds"))
  open <- nrow(review_provenance(result))
  cat(sprintf("%d exports inspected. %d files copied. %d files in the manifest.\n",
              nrow(result$files), nrow(output$copied), nrow(output$manifest)))
  if (!output$complete) {
    cat(sprintf("Review required before 01b. Open decisions: %d. The manifest stays empty until review is complete.\n", open))
  } else if (!nrow(output$manifest)) {
    cat("No exports were selected. 01b needs a nonempty manifest.\n")
  } else if (is.null(result$output_sns)) {
    cat("The manifest is complete. Set the deployment metadata file before running 01b.\n")
  } else {
    cat("The manifest is ready for 01b.\n")
  }
  invisible(output)
}
