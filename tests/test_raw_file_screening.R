suppressPackageStartupMessages(library(dplyr))
source("helpers_raw_data.R")
source("helpers_provenance_packets.R")
source("helpers_file_provenance.R")

# Retain the existing small format fixtures for the handoff contract.
work <- tempfile("raw-screening-")
dir.create(work)
raw_dir <- file.path(work, "raw")
dir.create(raw_dir)
sn <- sprintf("%08d", 1L)
packet_path <- file.path(work, "prefixed_command.csv")
writeLines(c(
  ">> #@#=00000002", "noise >> #,#@#=00000001", "noise >> !SPACE",
  "noise <<@E=$000000;&;&header#00000001", "noise <<@DD2030060100000000",
  "noise <<@D0000000ADC0000000"), packet_path)
decoded <- provenance_decode_packets(provenance_read_packets(packet_path))
stopifnot(nrow(decoded) == 1L, decoded$sn == sn, decoded$preceding_tag_sn == sn,
          decoded$tag_row == 2L, decoded$source_row == 6L, !nzchar(decoded$decode_issue))
direct_root <- file.path(work, "direct")
direct_dir <- file.path(direct_root, "visit_a")
dir.create(direct_dir, recursive = TRUE)
writeLines("9;2030.06.01 00:00;-32;0;-200;-200;8890;206;151;",
  file.path(direct_dir, "data_00000001_2030_06_01_0.csv"))
file.copy(packet_path, file.path(direct_dir, "command_00000001_2030_06_01_0.csv"))
direct <- inspect_file_provenance(direct_root, cache_dir = file.path(work, "direct-cache"), progress = FALSE)
stopifnot(direct$files$identity == "direct_verified", direct$files$saved_records == 1L,
          direct$files$timezone_differences == 1L)
name <- function(day, suffix = 0L) paste0("data_", sn, "_2030_06_", day, "_", suffix, ".csv")
put <- function(file, rows) {
  path <- file.path(raw_dir, file)
  writeLines(rows, path, useBytes = TRUE)
  path
}
rows <- c("0;2030.06.01 00:00;-32;20;-200;-200;100;206;0;",
          "1;2030.06.01 00:15;-32;20;-200;-200;101;206;0;")
old <- put(name("01"), rows)
latest <- put(name("02"), c("", rows[1], " \t", rows[2], ""))
changed <- put(name("03"), sub(";101;", ";102;", rows, fixed = TRUE))
windows_copy <- put(sub("\\.csv$", " (2).csv", name("01")), rows)
padded_copy <- put(sub("\\.csv$", " (3).csv", name("01")), c("", rows, " \t"))
empty <- put(name("04"), character())
blank <- put(name("04", 1L), c("", " \t"))
marker <- put(name("04", 2L), c("", "File is empty"))
for (path in c(old, latest, changed, windows_copy)) {
  command <- file.path(raw_dir, sub("^data_", "command_", basename(path)))
  writeLines(paste0("<< @E=$1;&;&header#", sn), command)
}
stopifnot(all(vapply(c(empty, blank, marker), function(path) inspect_raw_file_content(path)$empty, logical(1))),
          identical(inspect_raw_file_content(old)$content_md5, inspect_raw_file_content(latest)$content_md5))
before <- tools::md5sum(c(old, latest, changed, windows_copy, padded_copy, empty, blank, marker))
review_path <- file.path(work, "reviews.rds")
cache_dir <- file.path(work, "cache")
result <- inspect_file_provenance(raw_dir, review_path = review_path, cache_dir = cache_dir, progress = FALSE)
stopifnot(nrow(result$files) == 8L, sum(result$files$empty) == 3L,
          all(!is.na(result$files$filename_sn)),
          !any(result$files$identity == "direct_verified"),
          sum(result$files$disposition == "redundant") == 2L,
          sum(result$files$disposition == "selected") == 3L,
          !any(result$files$identity_hold), !nrow(result$history),
          all(is.na(result$files$accepted_sn)), !nrow(review_provenance(result)),
          identical(result$stages, c("inventory", "identity", "containment", "history", "selection")))
output <- write_provenance_outputs(result, file.path(work, "resolved"), file.path(work, "reports"))
stopifnot(output$complete, nrow(output$manifest) == 3L, all(output$manifest$serial == sn),
          !any(grepl("NA", output$manifest$file, fixed = TRUE)))

# Historical checks use positively confirmed references for the same sensor only.
old_at <- match(basename(old), result$base_files$file)
latest_id <- result$files$file_id[match(basename(latest), result$files$file)]
changed_id <- result$files$file_id[match(basename(changed), result$files$file)]
supported <- result
supported$base_files$identity[old_at] <- "direct_verified"
supported$base_files$accepted_sn[old_at] <- sn
supported <- provenance_apply_decisions(supported)
supported <- provenance_history(supported)
supported <- provenance_apply_decisions(supported)
stopifnot(nrow(supported$history) == 2L,
          all(supported$history$reference_id == supported$base_files$file_id[old_at]),
          all(supported$history$reference_identity_basis == "direct_verified"),
          supported$files$identity[supported$files$file_id == latest_id] == "history_supported",
          supported$files$identity[supported$files$file_id == changed_id] == "unconfirmed",
          !any(supported$files$identity_hold))
other_sensor <- result
other_sensor$base_files$identity[old_at] <- "reviewed_identity"
other_sensor$base_files$accepted_sn[old_at] <- sprintf("%08d", 2L)
other_sensor <- provenance_history(provenance_apply_decisions(other_sensor))
stopifnot(!nrow(other_sensor$history))

checked <- check_provenance_identity(supported, latest_id, sn)
stopifnot(nrow(checked$identity_review_evidence) == 1L,
          checked$identity_review_evidence$target_in_reference,
          checked$identity_review_evidence$shared_target_in_reference,
          !nrow(checked$decisions), identical(checked$files, supported$files))

# Containment preserves order and repeated occurrences; identity ignores these labels.
pair <- provenance_read_export(old)
one <- repeated <- reversed <- labelled <- pair
one$rows <- pair$rows[1L, ]
repeated$rows <- pair$rows[c(1L, 1L), ]
reversed$rows <- pair$rows[2:1, ]
labelled$rows$index <- 99
labelled$rows$tz <- 0
labelled$rows$error <- 151
forward <- provenance_compare_history(one, pair)
backward <- provenance_compare_history(pair, one)
stopifnot(forward$target_in_reference, !forward$reference_in_target,
          !backward$target_in_reference, backward$reference_in_target,
          !provenance_compare_history(repeated, pair)$target_in_reference,
          !provenance_compare_history(pair, reversed)$target_in_reference,
          provenance_compare_history(labelled, pair)$target_in_reference)

# Inject a synthetic positive contradiction without constructing download packets.
held <- result
held$matches <- tibble(file_id = changed_id,
  evidence_id = result$inventory$file_id[match(sub("^data_", "command_", basename(changed)), result$inventory$file)],
  block = 1L, recorded_sn = sn, connection_sns = sprintf("%08d", 2L), connection_conflict = TRUE,
  header_rows = "1", saved_records = 2L, downloaded_records = 2L, extra_raw_records = 0L,
  timezone_differences = 0L, ambiguous_clock = FALSE)
held <- provenance_apply_decisions(held)
output <- write_provenance_outputs(held, file.path(work, "resolved"), file.path(work, "reports"))
stopifnot(held$files$identity_hold[held$files$file_id == changed_id],
          held$files$disposition[held$files$file_id == changed_id] == "needs_review",
          !output$complete, nrow(output$manifest) == 0L)
approved <- correct_provenance_identity(held, changed_id, sn, "Reviewed synthetic connection conflict")
output <- write_provenance_outputs(approved, file.path(work, "resolved"), file.path(work, "reports"))
stopifnot(output$complete, nrow(output$manifest) == 3L, file.exists(review_path))
restored <- inspect_file_provenance(raw_dir, review_path = review_path, cache_dir = cache_dir, progress = FALSE)
restored$matches <- held$matches
restored <- provenance_apply_decisions(restored)
stopifnot(sum(restored$files$disposition == "selected") == 3L,
          restored$files$identity[restored$files$file_id == changed_id] == "reviewed_identity",
          !any(restored$files$identity_hold), !nrow(review_provenance(restored)))

# Changed evidence invalidates approvals and cannot leave a completed manifest.
extra <- file.path(work, "extra-evidence")
dir.create(extra)
writeLines("New review context", file.path(extra, "context.txt"))
stale <- inspect_file_provenance(raw_dir, evidence_dirs = extra, review_path = review_path, cache_dir = cache_dir, progress = FALSE)
stale$matches <- held$matches
stale <- provenance_apply_decisions(stale)
stopifnot(nrow(stale$stale_reviews) == 1L,
          stale$files$identity_hold[stale$files$file_id == changed_id])
output <- write_provenance_outputs(stale, file.path(work, "resolved"), file.path(work, "reports"))
stopifnot(!output$complete, nrow(output$manifest) == 0L,
          length(list.files(file.path(work, "resolved"), pattern = "^data_")) == 3L,
          identical(before, tools::md5sum(names(before))))
cat("Unconfirmed inputs, automatic copies, confirmed-history containment, and review guards passed.\n")
