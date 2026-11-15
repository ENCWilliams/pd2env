# Read the supported Lolly ADC download format. Never filter saved readings.
provenance_read_packets <- function(path) {
  bytes <- readBin(path, "raw", n = file.size(path))
  bytes[bytes == as.raw(0) | bytes > as.raw(127)] <- as.raw(63)
  lines <- strsplit(rawToChar(bytes), "\n", fixed = TRUE)[[1]]
  header_pattern <- "@E=\\$[0-9A-Fa-f]+;&;&[^#\\r\\n]*#([0-9]{8})(?![0-9])"
  binary <- stringr::str_detect(basename(path), stringr::regex("^binary_", ignore_case = TRUE))
  addressed <- stringr::str_detect(lines, "^[0-9A-Fa-f]{6,8};@D")
  # Retry prefixes can precede the protocol markers.
  received <- stringr::str_detect(lines, stringr::fixed("<<"))
  connection <- stringr::str_detect(lines, "@#=[0-9]{8}(?![0-9])")
  probe <- stringr::str_detect(lines, stringr::fixed("!SPACE"))
  header <- stringr::str_detect(lines, header_pattern)
  day_event <- stringr::str_detect(lines, "@E=\\$[0-9A-Fa-f]+;D;")
  active <- if (binary) addressed | header | day_event else received | connection | probe
  locations <- stringr::str_locate_all(lines[active], "@[^@\\r\\n]*")
  positions <- if (length(locations)) do.call(rbind, locations) else matrix(integer(), ncol = 2L)
  source_rows <- rep(which(active), vapply(locations, nrow, integer(1)))
  events <- tibble::tibble(
    source_row = source_rows, source_char = as.integer(positions[, 1]),
    token = stringr::str_trim(stringr::str_sub(lines[source_rows], positions[, 1], positions[, 2])))
  if (!binary && any(probe)) {
    events <- dplyr::bind_rows(events, tibble::tibble(
      source_row = which(probe),
      source_char = stringr::str_locate(lines[probe], stringr::fixed("!SPACE"))[, 1],
      token = "!SPACE"))
    events <- dplyr::arrange(events, source_row, source_char)
  }
  is_header <- startsWith(events$token, "@E=")
  is_connection <- startsWith(events$token, "@#=")
  is_data <- startsWith(events$token, "@D")
  events$sn_header <- events$connection_sn <- rep(NA_character_, nrow(events))
  events$sn_header[is_header] <- stringr::str_match(events$token[is_header], header_pattern)[, 2]
  events$connection_sn[is_connection] <- stringr::str_match(events$token[is_connection], "^@#=([0-9]{8})(?![0-9])")[, 2]
  is_day <- rep(FALSE, nrow(events))
  is_day[is_header] <- stringr::str_detect(events$token[is_header], "^@E=\\$[0-9A-Fa-f]+;D;")
  keep <- (!binary | addressed[events$source_row] | !is.na(events$sn_header) |
             is_day) &
    (!is.na(events$sn_header) | !is.na(events$connection_sn) | events$token == "!SPACE" |
       is_data | is_day)
  events <- events[keep, ]
  has_suffix <- is_data[keep] & grepl(";", events$token, fixed = TRUE)
  events$token[has_suffix] <- stringr::str_remove(events$token[has_suffix], ";.*$")
  address_text <- stringr::str_match(lines, "^([0-9A-Fa-f]{6,8});")[, 2]
  addresses <- address_text[addressed]
  line_address <- strtoi(address_text, 16L)
  events$memory_address <- line_address[events$source_row]
  header_address <- is_header[keep] & is.na(events$memory_address)
  events$memory_address[header_address] <- strtoi(stringr::str_match(
    events$token[header_address], "^@E=\\$([0-9A-Fa-f]+);")[, 2], 16L)
  # Address order puts binary day anchors before their addressed measurements.
  if (binary) events <- dplyr::arrange(events, memory_address, source_row, source_char)
  events <- events |>
    dplyr::mutate(tag_index = dplyr::na_if(cummax(ifelse(!is.na(connection_sn), dplyr::row_number(), 0L)), 0L),
                  preceding_tag_sn = connection_sn[tag_index], tag_row = source_row[tag_index],
                  session = cumsum(!is.na(connection_sn) | token == "!SPACE")) |>
    dplyr::group_by(session) |>
    dplyr::mutate(header_index = dplyr::na_if(cummax(ifelse(!is.na(sn_header), dplyr::row_number(), 0L)), 0L),
                  sn = sn_header[header_index], header_row = source_row[header_index]) |>
    dplyr::ungroup() |>
    dplyr::mutate(block = cumsum(session != dplyr::lag(session, default = -1L) |
                    dplyr::coalesce(sn, "") != dplyr::lag(dplyr::coalesce(sn, ""), default = "")))
  data_tokens <- function(x) as.character(unlist(stringr::str_extract_all(x, "@DD?[0-9A-Fa-f]+"), use.names = FALSE))
  list(events = events,
       representations_agree = if (binary) identical(data_tokens(lines[addressed]), data_tokens(lines[!addressed])) else NA,
       ignored_data_lines = if (binary) 0L else sum(!active & stringr::str_detect(lines, "@D")),
       repeated_binary_addresses = if (binary) sum(duplicated(addresses)) else NA_integer_)
}

provenance_decode_packets <- function(source) {
  events <- source$events
  if (!nrow(events)) return(tibble::tibble())
  is_header <- startsWith(events$token, "@E=")
  day_event <- rep(FALSE, nrow(events))
  day_event[is_header] <- stringr::str_detect(events$token[is_header], "^@E=\\$[0-9A-Fa-f]+;D;")
  is_date <- startsWith(events$token, "@DD")
  date_event <- is_date | day_event
  date_ok <- rep(FALSE, nrow(events))
  date_ok[is_date] <- stringr::str_detect(events$token[is_date], "^@DD[0-9]{14}[0-9A-Fa-f]{2}$")
  calendar <- rep(NA_character_, nrow(events))
  calendar[date_ok] <- paste0(substr(events$token[date_ok], 4, 7), "-", substr(events$token[date_ok], 8, 9), "-", substr(events$token[date_ok], 10, 11))
  tz <- rep(NA_integer_, nrow(events))
  tz[date_ok] <- suppressWarnings(strtoi(substr(events$token[date_ok], 18, 19), 16L))
  negative <- !is.na(tz) & tz > 0x50
  magnitude <- tz[negative] - 0x80
  tz[negative] <- -(trunc(magnitude / 16) * 10 + magnitude %% 16)
  day_parts <- stringr::str_match(events$token[day_event],
    "^@E=\\$[0-9A-Fa-f]+;D;([0-9]{4}/[0-9]{2}/[0-9]{2}),[0-9]{2}:[0-9]{2}:[0-9]{2}([+-][0-9]+)")
  calendar[day_event] <- gsub("/", "-", day_parts[, 2], fixed = TRUE)
  tz[day_event] <- suppressWarnings(as.integer(day_parts[, 3]))
  dated <- events |>
    dplyr::mutate(date_event = date_event, calendar = calendar, raw_tz = tz) |>
    dplyr::group_by(session) |>
    dplyr::mutate(date_index = dplyr::na_if(cummax(ifelse(date_event, dplyr::row_number(), 0L)), 0L),
                  date_row = source_row[date_index], calendar = calendar[date_index], tz = raw_tz[date_index]) |>
    dplyr::ungroup() |>
    dplyr::filter(stringr::str_starts(token, "@D"), !date_event)
  record <- substring(dated$token, 2L)
  supported <- grepl("^D[0-9]{4}[0-9A-Fa-f]{3}ADC[0-9A-Fa-f]{7}$", record)
  hour <- suppressWarnings(as.integer(substr(record, 2, 3)))
  minute <- suppressWarnings(as.integer(substr(record, 4, 5)))
  adc <- suppressWarnings(strtoi(paste0(substr(record, 6, 7), substr(record, 12, 13)), 16L))
  temp_raw <- suppressWarnings(strtoi(substr(record, 15, 17), 16L))
  temp <- ifelse(temp_raw >= 0x800, temp_raw - 0x1000, temp_raw) / 16
  # Match the inspected Windows ADC conversion, including its truncation rule.
  displacement <- ifelse(adc <= 255, 8890, ifelse(adc <= 1279, 0, trunc((adc - 1279) * (8890 / 32721) + 0.5)))
  calendar <- unique(dated$calendar)
  days <- as.Date(calendar, format = "%Y-%m-%d")
  day_at <- match(dated$calendar, calendar)
  valid_day <- !is.na(days) & format(days, "%Y-%m-%d") == calendar
  observed <- .POSIXct(as.numeric(days)[day_at] * 86400 + hour * 3600 + minute * 60, tz = "UTC")
  valid <- valid_day[day_at] & !is.na(hour) & hour >= 0L & hour < 24L &
    !is.na(minute) & minute >= 0L & minute < 60L
  # Preserve the previous reader's values for malformed clocks as well.
  invalid <- !valid & !is.na(dated$calendar)
  if (any(invalid)) observed[invalid] <- as.POSIXct(strptime(
    paste0(dated$calendar[invalid], sprintf(" %02d:%02d:00", hour[invalid], minute[invalid])),
    "%Y-%m-%d %H:%M:%S", tz = "UTC"))
  dated |>
    dplyr::mutate(datetime = observed, temp = temp, t2 = -200, t3 = -200,
                  adc = adc, um = displacement, sensor = 206,
                  decode_issue = dplyr::case_when(
                    !supported ~ "Unsupported packed record", is.na(sn) ~ "No downloaded sensor header",
                    is.na(calendar) ~ "Missing date header", !valid ~ "Invalid recorded clock", TRUE ~ "")) |>
    dplyr::select(block, session, sn, header_row, preceding_tag_sn, tag_row,
                  source_row, source_char, memory_address, date_row, token,
                  datetime, tz, temp, t2, t3, um, sensor, decode_issue)
}
