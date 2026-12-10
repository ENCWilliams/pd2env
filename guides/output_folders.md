# Generated folders and their contents

The workflow creates output folders as the relevant chunks run. You do not need to create them first. A folder can be absent when its stage or package route has not run, and some reports or figures are written only when there are findings or a view is selected. `00b_` defines the shared output paths but does not create their folders.

Paths below are fixed locations relative to the project root containing `pd2env.Rproj`. `00b_` defines `precleaned_dir`, `package_input_dir`, `l1_dir`, `l2_dir`, `l2_corr_dir`, `agg_dir` and `python_output_dir` once; the other stage-specific folders are defined in their notebooks. Output locations are not editable `00a_` settings. Raw-download, deployment, FLUXNET and correction-file input paths remain editable there.

The standard output folders are ignored by Git because they contain private measurements, derived results or review records. If workflow code changes an output location, update its ignore protection as part of that change. See [run order](../README.md#using-the-pd2env-stages) and [the ignore rules](../.gitignore).

## Shared raw-data preparation: `01a_`–`01c_`

| Created by | Folder | Contents and use |
|---|---|---|
| `01a_` | `01a_same_date_resolved/` | Selected copies of original downloads, plus `resolved_file_manifest.csv`. Copies retain their source contents, with reviewed sensor labels where approved. `01b_` reads only the completed manifest. |
| `01a_` | `01a_resolution_reports/` | Evidence and decisions behind each file selection. See the [file-by-file guide](#download-review-files). |
| `01b_` | `01b_full_series/` | One reconciled, deployment-assigned measurement file per tree/organ stream, named `series_<series_id>_full_series.csv`, and `series_manifest.csv`. The manifest lists the files for `01c_` and the `errflag_keep` selection that produced them. |
| `01b_` | `01b_merge_reports/` | Timestamp, source-row, timezone, deployment and duplicate-resolution reports, deployment metadata and observation provenance, annual raw completeness and a missingness figure. `within_download_duplicate_counts.csv` records each SN’s first usable local date, the source file’s UTC download date, rows removed by each bound and the remaining within-file duplicates before and after exact matches are collapsed for downloads retained by the containment check. `download_reconciliation_summary.csv` identifies each sensor’s latest and starting files and counts starting conflicts, filled timestamps and disputed additions. `recovered_intervals.csv` lists the times supplied by older downloads in consecutive runs. `pooled_reading_conflicts.csv` records each eligible source occurrence at tied times in the starting file or at a gap, including its file role, original index, physical line, reading, copy count and timestamp decision. `file_order_review.rds` contains the original per-file recorded rows in physical order, their cleaning status and clock or index jumps. `dropped_reading_ranges.csv` gives consecutive dropped sampling slots by sensor and deployment in site standard time. `dropped_reading_percentages.csv` gives dropped and observed counts and percent lost within usable deployments, for each sensor SN over its full history and each observed local year, with the corresponding tree/organ IDs. The knitted report plots each affected stream with a tick at every dropped slot. `source_filter_log.csv` counts pre-project rows and removals for the grid, flags and date bounds. For the grid check, `rows_nonzero_seconds` counts every removed row with nonzero seconds and `rows_off_grid` counts the remaining off-grid rows at whole minutes. Their sum is the removal total shown in the notebook. For late readings, `rows_past_download` counts source rows and `rows_after_download` counts their distinct timestamps. `timestamp_exclusion_log.csv` identifies unreadable timestamps, nonzero seconds and off-grid times by source file and line. The optional flag comparison at the end of the notebook writes `flag_filter_comparison.csv` to compare duplicate and missing indices, repeated timestamps and gaps on the project grid before and after flag filtering. `raw_off_grid_observations.csv` checks the retained series after reconciliation. See the [reconciliation and deployment reports](#reconciliation-and-deployment-reports) to trace individual readings. |
| `01c_` | `01c_eda_plots_reports/` | Point dendrometer metadata, missing-value, error-flag, measurement-range and displacement-limit tables, the site-wide sampling-gap summary and per-series traces. `error_flag_report.csv` gives the total nonzero rows for each input series file, including zero, and a count for every selected or observed code. A code absent from a file has count zero. The full-record PDF (`00_raw_displacement_and_precipitation_by_series.pdf`, with the configured prefix and date suffix) shows one tree/organ per page. Raw displacement (µm), the tower precipitation strip and sensor T1 (°C) share a date axis. Nonzero error flags are marked on the displacement trace. The precipitation strip distinguishes measured precipitation, measured zero and no data available. Annual coverage appears in the notebook. The optional [sensor and tower temperature plots](../01c_qaqc_precleaning.Rmd#compare-sensor-and-tower-temperature) display interactively. |
| `01c_` | `01c_precleaned/` | The shared `precleaned_data.rds` and CSV contain full histories of all series with reviewed readings. The folder also holds site, time zone and retained-flag settings, status for every input series, and the site-wide series and deployment manifests. |

In `01c_`, `metadata_review_summary.csv` gives the percentage of unexpected values for each metadata field in each stream. `metadata_unexpected_values.csv` gives the exact count of each unexpected value by stream and field. `raw_sensor_ranges.csv` gives the minimum and maximum T1 temperature (°C) and raw displacement (µm) for each sensor serial number across its retained record. `displacement_limit_periods.csv` lists every period with readings at or above the TOMST limit of 8,890 µm for each sensor and tree/organ. Each row gives the first and last recorded times at or above the limit, the reading count, peak displacement and the time of the next reading below the limit. A blank `next_below` means no subsequent reading fell below the threshold before the final recorded displacement. Use the gap summary for missing intervals and inspect raw displacement traces for flat stretches. After this site-wide review, choose the series and shared date range for export in `02a_`. [Saved readings and selection](precleaned_data_and_package_inputs.md#checkpoint)

`01a_` can copy clear selections while other cases remain open, but its completed manifest stays empty until the required output decisions are settled. [Download selection diagram](workflow_diagrams.md#verify-download-identity-and-select-exports)

### Download review files

In `01a_resolution_reports/`, start with **`review_cases.csv`** to see what needs your decision or **`file_provenance_report.md`** for the full inspection. To act on a case, use [Review an open case in RStudio](../01a_resolve_same_date_duplicates.Rmd#inspect-one-case-in-rstudio). A CSV with only a header has no entries.

The Markdown report and CSV tables summarize the same inspection. Their filenames stay consistent across runs so the notebook’s review links keep working.

#### Inspection and decisions

| File | What it contains and why |
|---|---|
| `file_provenance_report.md` | Brings together file selections, identity evidence, comparisons and open cases so you can review the inspection in one place. |
| `review_cases.csv` | Lists each open sensor-label or whole-file decision and the filenames involved so you can find the case in the RStudio review menu. |
| `same_date_resolution_log.csv` | Gives the number of exports, selection status, chosen filename and reason for each eligible sensor and download date so you can see how each group was handled. |
| `selected_file_copies.csv` | Links each copied filename to its original path and verified checksum so you can trace a copy back to its download, even while other cases remain open. |
| `identity_review_evidence.csv` | Records checks of a proposed sensor label against download evidence and other dates, including agreement at shared times, so you can evaluate a relabeling before approving it. |
| `review_decisions.csv` | Lists your decisions in the order you recorded them, with the file ID, action, accepted sensor number for a correction, reason and UTC review time. Excluding a group adds one row per affected file. |
| `review_console_transcript.txt` | The RStudio review chunk appends a dated record of the conversation each time it runs, including menus, replies, displayed evidence and status updates, even when you leave a case open. |
| `stale_reviews.csv` | Lists earlier decisions that the current inspection skipped because their saved inputs, sensor scope or selection rules no longer match. |
| `approved_reviews.rds` | R creates this file at your first recorded decision and stores each choice with its inspection so it can reapply matching decisions on later runs. |
| `inspection_result.rds` | Saves the inspection state that the RStudio review menu loads so you can return to an open case after knitting or restarting R. |

#### Evidence behind the inspection

| File | What it contains and why |
|---|---|
| `file_identity_log.csv` | Gives one row per input export with its filename sensor, accepted sensor, identity result, selection status and reasons so you can trace an individual file. |
| `empty_files_log.csv` | Lists exports that are empty, contain only blank lines or carry only a file-empty marker so you can account for downloads that contributed no readings. |
| `identical_files_log.csv` | Records the finding for each same-date pair compared, including exact copies, partial records and pairs where neither contains the other, so you can check why a file was marked redundant or left open. |
| `supporting_file_inventory.csv` | Lists the supporting files found alongside the data exports, with file IDs, paths, types and checksums, so you can locate the source named in an evidence table. |
| `downloaded_content_matches.csv` | Lists download blocks that contain all of an export’s readings in order, with header and connection sensor labels so you can see whether they support the filename. |
| `source_row_examples.csv` | Pairs selected export rows with their matching download-record rows so you can inspect a direct match in the original files. |
| `skipped_raw_evidence.csv` | Records why a candidate command or binary record could not establish a complete match, so you can distinguish decoding problems from unsuccessful comparisons. |
| `other_date_comparisons.csv` | Shows whether an unconfirmed export is contained in a confirmed same-sensor export from another date, or the reverse, so you can judge how much of its history is supported. |
| `other_date_source_examples.csv` | Reserves a place for example row matches across dates and currently contains only a header because the history check saves its findings in `other_date_comparisons.csv`. |
| `save_ledger_context.csv` | Extracts filenames, save text and logged byte and row counts from available save logs so you can trace when a file was saved. |

#### Evidence for one same-date choice

When an open case has two or more candidate exports, displaying that case generates four files with the same sensor and date in their names. The report remains available after you record a decision.

| File | What it contains and why |
|---|---|
| `same_date_<sensor>_<date>.html` | Shows what keeping each export would leave out and the sensor evidence for the disputed readings so you can make the whole-file choice. |
| `same_date_<sensor>_<date>_readings.csv` | Lists each reading in each comparison direction, its original row and its match or difference so you can look up exactly which timestamps or measurements are at stake. |
| `same_date_<sensor>_<date>_sensor_matches.csv` | Gives source-row ranges, sensor labels and connection tags for runs of matching readings so you can trace them to a download block or another sensor’s export. |
| `same_date_<sensor>_<date>_summary.rds` | Saves the tables, notes and file checksums so R can reopen the comparison quickly and rebuild it if the evidence or report files change. |

#### Working files

Each scan creates a `cache_*/` folder for work R can reuse during that inspection. A temporary `case_*/` folder holds a same-date report while R finishes writing it.

| File inside `cache_*/` | What it contains and why |
|---|---|
| `csv_*.rds` | Saves parsed export readings and any read problems so R can compare the same download several times without parsing it again. |
| `raw_*.rds` | Saves decoded command or binary records and any decoding problems so later evidence checks can reuse them. |
| `identity_*.rds` | Saves an export’s direct identity result and supporting matches or failed attempts so returning to the same cache can avoid repeating that check. |

### Reconciliation and deployment reports

Use these files in `01b_merge_reports/` to check which source reading was retained or why a reading was excluded. The filenames below use the configured report prefix and date suffix when enabled.

| File | What to check |
|---|---|
| `series_observation_provenance.csv` | For each retained reading, find its tree, organ, deployment, sensor and original file, index and line. |
| `deployment_exclusion_log.csv` | For each reading excluded by deployment dates, check its timestamp, deployment status and applicable date limits. |
| `merge_resolution_log.csv` | See which ties were resolved by preferring flag 0 or the expected sensor code. If neither preference was needed, the log contains only its header. |
| `series_timestamp_conflicts.csv` | If multiple readings map to the same series and timestamp, `01b_` writes the series ID, timestamp and count here and stops for review. |

## Package inputs: `02b_`

`02_package_inputs/` contains shared `input_settings.csv`, `checkpoint_checksums.csv`, `export_coverage.csv`, `format_status.csv`, and copies of the checkpoint's series/deployment manifests and precleaning status. Its package subfolders are created for the formats selected in `package_outputs`.

| Subfolder | Contents |
|---|---|
| `02_package_inputs/treenetproc/` | `inputs.rds` and `inputs.csv` contain one long table with `ts`, `series` and `value` across all selected series. Displacement is in micrometers and the `_temp` series hold sensor T1 in °C. |
| `02_package_inputs/dendRoAnalyst/` | `inputs.rds` and `inputs.csv`, with one measurement column per selected series, in millimeters. |
| `02_package_inputs/dendrometeR/` | `inputs.rds` and `inputs.csv`, with a regular raw-cadence grid and values in micrometers. Missing slots remain `NA`; incompatible series are recorded in `format_status.csv`. |

`process_series` and `process_period` limit these package inputs while the shared checkpoint retains the other usable observations. [Formats, units and loading examples](precleaned_data_and_package_inputs.md#package-formatting)

## Reviewed treenetproc route: `03a_`

The four sections of `03a_treenetproc.Rmd` keep the existing folder names below so saved intermediate results remain usable. Their older `03a_`–`03d_` prefixes identify folders, while the notebook stages now identify the three packages.

| Created by | Folder | Contents |
|---|---|---|
| `03a_` alignment section | `03a_L1_output/` | `<series_id>_L1.rds` files containing native time-aligned data, and an `l1_summary.csv` report of row counts, dates and missing dendrometer/temperature values. L1 review plots display in the notebook or graphics device. |
| `03a_` cleaning section | `03b_L2_output/` | Automatically cleaned `<series_id>_L2.rds` files, the `l2_status.csv` report and one `<series_id>_L2_review_full.png` per series showing aligned and cleaned displacement with automatic cleaning flags. Year and month close-ups appear in the notebook. The optional native diagnostics open in RStudio. |
| `03a_` corrections section | `03c_L2_corrected/` | Reviewed `<series_id>_L2corr.rds` files, `corrections_status.csv`, and a fixed `reviewed_batch.rds` with the batch settings, checkpoint, outcomes and fingerprints of successfully written files. Each successful series also has a `<series_id>_reviewed_history.png` figure with the report prefix and optional date suffix. |
| `03a_` export section | `03d_dendro_output/` | The combined CSV and matching metadata for `05b_`, plus run metadata and flag summaries. The export uses the same successfully reviewed files as `04_`. |
| [Optional treenetproc analyses](../03a_treenetproc.Rmd#optional-analyses) | `03d_dendro_output/` | Annual season estimates, PNG summaries of growth and tree water deficit, and settings for each output when run. |

The combined export is named `combined_dendro_data_<date>.csv`, with a matching `combined_dendro_data_<date>_metadata.csv`; `<date>` is the last local observation date, written as year_month_day. `growing_season_<date>.csv` uses the same suffix. These exports keep the processing grid selected by `reso`; the later merge's point selection does not overwrite them. [Export section](../03a_treenetproc.Rmd#season-timing-export-and-figures)

Report names such as `l1_summary.csv`, `l2_status.csv`, `corrections_status.csv`, `run_metadata.csv` and `flag_summary.csv` can receive `report_prefix` and the optional run-date suffix. The per-series RDS names stay fixed.

## Standalone package routes and comparison: `03_`–`04_`

| Created by | Folder | Contents |
|---|---|---|
| `03b_dendRoAnalyst.Rmd` | `03_dendRoAnalyst_output/` | `growth.csv` holds the zero-growth values and `processing_status.csv` gives the per-series outcomes. `results.rds` holds the native results, run settings and package versions for `04_`. |
| `03b_dendRoAnalyst.Rmd` | `03_dendRoAnalyst_output/stem_cycle/` | The same three files for the stem-cycle method, with phase-3 increment magnitudes and end times in `growth.csv`. |
| `03c_dendrometeR.Rmd` | `03_dendrometeR_output/` | The same three files for dendrometeR. `growth.csv` holds the reported phase-3 increments. `results.rds` retains native phases and cycle statistics when available and records the configured gap-filling function in `settings$gap_filling_function` for new runs. |
| `04_` | `04_growth_comparison/` | Parent folder for the two separate comparisons below. |
| `04_` | `04_growth_comparison/zero_growth/` | `growth_since_start.png` shows the increase in each running maximum from the first shared observation on a common micrometer scale. `growth_change.csv` gives the endpoint estimates and `twd_difference.csv` compares timestamp-paired tree water deficits. `results.rds`, `processing_status.csv`, `growth.csv`, `comparison.csv` and `growth_comparison.png` retain the native results, status and display. |
| `04_` | `04_growth_comparison/zero_growth/overlays/` | One 300-dpi `<series_id>_zero_growth.png` per selected series and a combined `zero_growth_overlays.pdf`. Each panel overlays both packages’ growth estimates and marks paired timestamps where they differ. |
| `04_` | `04_growth_comparison/stem_cycle/` | The native results, status, growth and comparison files and full-period figure for dendrometeR versus dendRoAnalyst. `growth_comparison.png` plots increments by end time across the study period. `increment_summary.csv` compares event counts and median magnitudes. |
| `04_` | `04_growth_comparison/stem_cycle/overlays/` | For each comparable series, `<series_id>_increment_count.png` shows both cumulative counts and timestamp-level disagreement about increment status. `<series_id>_increment_magnitude.png` shows each event at its end time on a shared micrometer scale. Both are 300-dpi PNGs. `stem_cycle_overlays.pdf` collects the figures or records that no paired results were available. |
| `04_` | `data/comparisons/<archive>/` | Private copy of `04_growth_comparison/`, `03c_L2_corrected/`, `03d_dendro_output/`, `03_dendRoAnalyst_output/` and `03_dendrometeR_output/`, including older dated exports in those folders. Names use the report prefix (or site ID), study period and optional run date in YYYYMMDD format. A repeat adds `_2`, `_3` and so on immediately after the period. |
| `04_` | `data/comparisons/<archive>/settings_and_choices/` | Open `settings.csv` for the saved package batch settings, recorded stage settings and the selected study period. Settings on disk when the copy was made are labeled separately. `files.csv` indexes the archived workflow sources, starter and private settings files, deployment metadata, reviews, Console transcript, registry, and checkpoint and package-input records. |

An existing `comparison.csv` in a standalone `03b_` or `03c_` output folder belongs to an earlier run. Use `growth.csv` for the current standalone values.

As stages run, they write `<stage>_settings_used.csv` beside their outputs. These files preserve settings loaded from the starters and private notebooks, changes from reloading a setting, values at output and defaults for the recorded package functions. The treenetproc review also saves the submitted correction rows and reasons with its batch for export as `reviewed_corrections.csv`. Consult the correction status to see which series completed. For older batches, use the available settings and decision records listed in the archive. Merge settings and any existing merge metadata describe the separate optional `05b_` route.

For full-record runs, the `03b_` and `03c_` results keep `settings$period` as `NULL` and save the earliest and latest exported timestamps across the selected series in `settings$input_span`. Plots and optional weather summaries use that span.

Each new `03b_` method result records its gap-filling choice, interpolation method and smoothing window. The zero-growth result also records the daily drought-index settings. New `03c_` results record the gap model, peak and trough thresholds, increment-onset rule and cycle-statistic smoothing window.

The optional [03b weather export](../03b_dendRoAnalyst.Rmd#phase-weather) writes `phase_weather.csv` in each available dendRoAnalyst method folder. It records phase boundaries, means and contributing half-hour counts for tower air temperature (°C), vapor pressure deficit (hPa) and relative humidity (%), plus precipitation totals (`precipitation_mm`), coverage (`precipitation_coverage`) and wet boundaries. Rerun the optional section to refresh these files after changing the saved phases or tower data.

The optional [03c precipitation export](../03c_dendrometeR.Rmd#precipitation-context) writes `phase_precipitation_context.rds` in `03_dendrometeR_output/`. It holds the batch settings, series outcomes, timestamped phase observations and a separate table of tower half-hours. Use `interval_start` to look up a measured amount. Rerun the section after changing the saved phases or weather input.

The standalone plots appear in the notebook or graphics device. Stage `04_` saves the shared-scale growth figure and both full-period pd2env comparison figures. The package functions also produce `zero_growth/native_zero_growth.pdf` and `stem_cycle/native_stem_phases.pdf`. The second PDF places both phase plots for a tree on one page, with the same dates and displacement scale. Status files retain workflow blocks, native errors, warnings and cases with no returned output. [Native quantities and interpretation](growth_comparison.md)

Package demonstrations at the end of each package notebook use separate in-session objects and do not replace these files or create new pipeline export folders. Their chunks are skipped during knitting. The optional dendRoAnalyst Shiny application, if started manually, uses the ignored `03_dendRoAnalyst_output/` directory for its own working files. Keep any manually saved demonstration results private.

## Environmental merge: `05b_`

`05_environmental_output/` contains the selected dendrometer boundary points joined to FLUXNET half-hours. `merge_reso` selects existing points without averaging, interpolation or timestamp shifts; the original `03a_` export remains intact.

| File | Contents |
|---|---|
| `AMF-aligned.csv` | Selected environmental columns and dates, with both interval boundaries in the configured fixed timezone. |
| `AMF-combined.csv` | Union of selected dendrometer points and FLUXNET half-hours, including timestamps present in only one source. |
| `AMF-combined-dendro-only.csv` | Combined rows where at least one dendrometer-series field is present. |
| `AMF-combined-dendro-only-varsubset.csv` | The smaller selected-column export from those rows. |
| `AMF-combined-dendro-only-varsubset-stats.csv` | Date coverage and missing-day counts for the smaller export. |
| `combined-dendro-<series_id>.csv` | One file per series containing its selected boundary points before environmental columns are added. |
| `alignment_coverage.csv`, `merge_run_metadata.csv` | Per-series overlap; processing and merge resolutions; selection method, source checksums and run settings. |

FLUXNET keeps its half-hourly rows even when `merge_reso = 60` selects hourly dendrometer points. Missing values remain missing. [Merge settings and outputs](../05b_merge_environmental_data.Rmd#inputs-and-alignment)

## Supporting folders and files

| Folder or file | Created by and purpose |
|---|---|
| `01a_resolution_reports/cache_*/` | `01a_` creates working RDS caches of parsed inputs and identity evidence. These support provenance inspection and can remain after the run; they are not a completed stage handoff. |
| `05_environmental_output/.alignment-*/` | `05b_` temporarily stages output tables while input and overlap checks run. Final files move into the parent output folder after those checks; the temporary directory is normally removed when the merge exits. |
| `<notebook>.html`, `<notebook>_files/` | Knitting creates the HTML preview beside the notebook and may create a supporting folder for figures/assets. Some assets are embedded in the HTML, depending on rendering options. |
| `renv/library/` | Project package installations managed by renv. Restore packages from `renv.lock`; do not copy an installed library between projects. |
| `.Rproj.user/` | Local RStudio project/session metadata, created by RStudio. |
| `python/__pycache__/` | Compiled Python-module cache files if the local module is imported. |

Project startup creates missing private `00a_edit_site_settings.Rmd`, `02a_edit_data_selection.Rmd`, `02c_edit_package_settings.Rmd` and `05a_edit_merge_settings.Rmd`. It uses an older private copy when one is available and the public starter otherwise. The manual-corrections section of `03a_` prepares the private correction CSV at `corrections_csv` (default `dendro_corrections.csv`) and reloads the saved rows before applying them. These private files default to the project root.

Raw-download folders, the deployment CSV and the FLUXNET input are supplied by the user; the workflow does not download or populate them. Keep raw data and supporting download records under the same `raw_dendro_dir` parent, with subfolders as needed.

Reruns can overwrite fixed filenames while leaving older dated files or unselected-series files in place. Use the current manifests, coverage/status tables and matching export metadata to identify the active outputs. Additional legacy folder names in `.gitignore` protect older results; they are not folders generated by the current stages. [Rerun guidance](precleaned_data_and_package_inputs.md#later-downloads)
