# Compare preprocessing workflows

This plan compares how pd2env, myClim, and Akronix/dendro import and reconcile the same downloads. Record differences in behavior and preparation before proposing any reconciliation change. [Akronix/dendro](https://github.com/Akronix/dendro)

## What overlaps

- **Import.** myClim supports native TOMST formats. Confirm the exact export layout and units on the test case. [Supported formats](https://labgis.ibot.cas.cz/myclim/reference/mc_data_formats.html) · [Import metadata](https://labgis.ibot.cas.cz/myclim/reference/mc_read_data.html)
- **Overlap.** myClim's `mc_join()` compares selected sensors within each point dendrometer’s sensor group and can ask the user how to resolve conflicts. pd2env selects a file per date, then reconciles records across dates. [myClim join](https://labgis.ibot.cas.cz/myclim/reference/mc_join.html) · [pd2env rules](deployment_metadata.md#exact-reconciliation-rules)
- **Deployment.** myClim can crop by locality and point dendrometer. Test what preparation is needed for dated tree/organ routing, boundary days, `use_from`, and observation provenance. [myClim cropping](https://cran.r-universe.dev/myClim/doc/manual.html#mc_prep_crop) · [Deployment contract](deployment_metadata.md)

## Step-by-step evaluation

### 1. Choose one question and a small case

Start with overlapping downloads from one independently verified point dendrometer. Include an overlap with different readings. Add a third download only if needed to test pd2env's support rule. Use a separate case for a documented move or replacement.

### 2. Make an isolated comparison workspace

Use a separate R project and read the original files in place. Record R and package versions, source hashes, the date range, the point dendrometer’s identity, units, cadence, clock convention, and known deployment dates. Keep the results private. The reviewed myClim version was 1.5.1.

### 3. Try direct myClim import before cleaning

Give `mc_read_data(files_table, clean = FALSE)` one locality and a table with `path`, `locality_id`, and `data_format = "TOMST"`. If specified, `step` is in seconds. Compare counts, time bounds, missingness, sensor names, units, and retained source evidence. Check displacement units before converting `Dendro_raw`. Record import problems without editing the source files.

### 4. Run myClim's cleaning and joining explicitly

Keep the original import. Compare the result of `mc_prep_clean()` and its `mc_info_clean()` report for timestamp shifts, duplicates, and inserted rows. Cleaning can still change timestamps with `resolve_conflicts = FALSE`. [Cleaning behavior](https://labgis.ibot.cas.cz/myclim/reference/mc_prep_clean.html)

For `mc_join()`, review the version's serial grouping and `by_type`, set `comp_sensors` for temperature and displacement, and start with `tolerance = NULL`. Record each conflict, choice, reason, and resulting coverage.

For example, suppose three flag-0 downloads A, B and C share a timestamp. A and C agree on all measurements and B differs. pd2env keeps the version supported by A and C. Given A, B and C in that order, myClim joins the series two at a time and may ask the reviewer to resolve the disagreement between A and B before considering C. [Join implementation](https://rdrr.io/cran/myClim/src/R/join.R)

A file-order check in myClim 1.5.1 used two downloads with the same start time and different end dates. The join finished with the longer file first. With the shorter file first, the reviewer stopped the run after 5.7 minutes. Only one order finished, so the effect on runtime and retained values remains open.

### 5. Run the pd2env baseline on those inputs

Configure the same files, timezone, cadence, and deployment facts in an isolated pd2env copy. Run `01a_` and `01b_` and review identity, selection, timestamp, resolution, and deployment reports. Record a deliberate stop as an outcome. Record the `errflag_keep` selection applied in `01b_`. Compare its output before gridding or growth processing.

### 6. Compare the retained observations

Use common units and an outer join on UTC instants. Keep the original clock labels and report shifted timestamps separately. Use `anti_join()` to check observations unique to each route. Record timestamp, values, temperature, source evidence, and decision. Distinguish inserted grid rows from observations, and use the same window and cadence for missingness. Plot one disagreement.

### 7. Check one move or replacement and inspect Akronix/dendro

Write the expected dated assignments, then test myClim's `crop_table` in UTC and compare pd2env's assignment and collision reports. A full-history download spanning assignments may require separate in-memory segments.

For Akronix/dendro, inspect `README.md`, `process-dendro.R`, `lib-dendro.R`, and `generate_data+clim.R` for import, precleaning, treenetproc calls, and merge. Record its revision if you run any code.

### 8. Make a bounded decision

Classify each requirement as native support, support with preparation, different policy, or unassessed. Review one case, its observation table, one plot, and the recorded choices before broadening the comparison. A production policy change requires separate review.
