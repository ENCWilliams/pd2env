# Shared precleaned data

`01c_` checks the files listed in `01b_`'s `series_manifest.csv`. After reviewing the site-wide traces and gaps, [choose the series and one shared time frame](../01c_qaqc_precleaning.Rmd#finish-qc-and-choose-the-study-data). `01c_` saves the selected series. `02b_` applies the dates when formatting package inputs.

## Checkpoint

`01c_` creates the standard `01c_precleaned/` folder automatically when saving the checkpoint. `00b_` defines its fixed path as `precleaned_dir`; it is not an editable `00a_` setting. `02b_` and later stages read this shared checkpoint. [Generated folders and contents](output_folders.md)

| File | Contents |
|---|---|
| `precleaned_data.rds`, `precleaned_data.csv` | Long observations with typed R timestamps or explicit fixed-offset CSV timestamps |
| `processing_selection.rds` | Record of the tree/organ series and inclusive processing dates loaded from `02a_edit_data_selection.Rmd` at the last `01c_` save. A `NULL` series choice includes every series listed by `01b_`. A `NULL` period includes all dates. |
| `precleaning_settings.csv` | Format version, site, timezone, retained error flags and the record of zero handling |
| `precleaning_status.csv` | Row counts and status by series, including empty or failed series |
| `series_manifest.csv`, `deployment_manifest.csv` | Series identity and deployment metadata |

The observation columns are `series_id`, `site_id`, `tree_id`, `organ`, `ts`, `value`, `temperature`, and `errflag`. `value` is in micrometers and `temperature` is TOMST T1 in degrees Celsius. The RDS represents the original UTC instants in `project_tz`.

- `errflag_keep` defaults to `c(0)`. Choose eligible codes in the private `00a_` notebook. `01b_` applies that choice before reconciling duplicates. The `01c_` metadata table shows the percentage of retained flags that are missing, unreadable or outside the recognized codes `0, 1, 34, 151`. The flag-count CSV gives each file's nonzero total and per-code counts, including zeros. [Flag meanings and selection guidance](../templates/00a_edit_site_settings.Rmd#choosing-which-error-flags-to-keep)
- A zero measurement stays zero on rows with a retained flag. Rows missing both dendrometer and temperature are dropped. The checkpoint records `drop_zero_values` as `FALSE`.
- Status counts start after timestamp QC and duplicate collapse. Earlier exclusions and expected raw coverage are in the `01b_` reports.
- The checkpoint keeps observed times and source units. Package gridding and scientific processing happen later.

Report names use `report_prefix` and `add_date_suffix`. Data, manifest, checkpoint, and package input names stay fixed.

## Package formatting

After the site-wide `01c_` review, edit and save `process_series`, `process_period` and `package_outputs` in your private `02a_edit_data_selection.Rmd`. All three formats and the full record are selected by default. `02b_` reads the shared checkpoint once, then selects series, dates, and the measurement columns before widening or gridding. Date bounds are inclusive local timestamps in `project_tz`. The original `01b_` files retain all series. `01c_` saves the full observed histories of the chosen series. The workflow can create these exports using its shared R dependencies. Outputs go to the fixed `02_package_inputs/` folder, defined as `package_input_dir` in `00b_`.

| Subfolder | Files | Shape and units |
|---|---|---|
| `treenetproc/` | `inputs.rds`, `inputs.csv` | One long table with local `ts` strings, `series`, and `value`. Displacement values are in micrometers and sensor T1 values in °C appear under the corresponding `_temp` series. |
| `dendRoAnalyst/` | `inputs.rds`, `inputs.csv` | Wide table with `Time` first, dendrometer values divided by 1,000 to millimeters |
| `dendrometeR/` | `inputs.rds`, `inputs.csv` | Numeric wide table in micrometers with timestamp row names, stored as the first CSV column |

All clock labels use `project_tz` and include seconds. treenetproc keeps each series' observed timestamps. dendRoAnalyst keeps the union of observed timestamps. dendrometeR inserts `NA` rows at the configured raw cadence from the first to last retained timestamp across series. A series with off-grid measurements is omitted from that package's input and marked `blocked` in `format_status.csv`; compatible series and other package formats are still written. No observations are rounded or removed from the shared checkpoint. Only treenetproc receives temperature.

`format_status.csv` has one row per selected series/package, with `series_id`, `package`, `status`, and `message`. `ok` means formatting completed, not that native processing or scientific QC passed. The processing runners retain blocked series in their roster and record the formatting reason without calling the native package for that input.

The dendRoAnalyst runner selects each series' observed measurements from the wide table before its native preparation step. Timestamps contributed only by another series cannot trigger its cadence check. Native preparation recreates missing raw-cadence slots; it does not fill them unless filling is enabled.

Exports preserve measurement gaps within the selected period. The series manifest, status and coverage describe the series chosen in `01c_`. The deployment manifest still describes the site. `input_settings.csv` records the package selection plus `process_series`, `process_start`, and `process_end`. Missing selection values mean all series or dates. Use `export_coverage.csv` to review the counts and observed spans within the selected period. Its `selected_for_export` field identifies the chosen series. The copied precleaning status covers the full reviewed series.

### Reading the exports

- **treenetproc 0.1.4.** `03a_` passes local clock strings and the fixed timezone to `proc_L1()`, which creates the `reso` grid. The default follows the configured instrument interval (15 minutes in the starter); reviewed outputs keep this grid through its export section. `05b_` separately selects existing boundary points using `merge_reso` (30 minutes by default), without averaging or changing the original export. Native L1 alignment handles irregular observed times. The final comparison uses the saved reviewed growth. Constant or all-missing channels may be dropped. Review a missing T1 warning before L2 can use sample frost temperatures. Series names `ts`, `series`, or names containing `temp` or `prec` conflict with this format. Very small samples with all unique values can also fail the package's input check.
- **dendRoAnalyst 2.0.0.** Prefer the RDS, which preserves typed `Time` and numeric columns. For CSV, read `Time` as text and parse it in `project_tz`. The package reader can interpret local clock strings as UTC during type inference.
- **dendrometeR 1.1.1.** Keep numeric columns, regular spacing, and timestamp row names. The row labels represent the fixed local clock. The package treats them as GMT for interval calculations. `phase_def()` needs gap-free or filled data.

```r
analyst <- readr::read_csv(
  file.path(package_input_dir, "dendRoAnalyst", "inputs.csv"),
  col_types = readr::cols(.default = readr::col_double(), Time = readr::col_character())
)
analyst$Time <- as.POSIXct(analyst$Time, tz = project_tz, format = "%Y-%m-%d %H:%M:%S")

dm <- read.csv(file.path(package_input_dir, "dendrometeR", "inputs.csv"),
               row.names = 1, check.names = FALSE, na.strings = "NA")
dm[] <- lapply(dm, as.numeric)
```

## Later downloads

Reuse the same [package environment](../README.md#r-package-environment) for new measurements. Save the current run's settings, correction CSV and results together before refreshing outputs.

1. Put the later original downloads and available supporting files under the same `raw_dendro_dir` set in `00a_edit_site_settings.Rmd`. Keep vendor filenames, file contents and earlier originals needed for the full history. Data and supporting files can occupy separate subfolders. `01a_` searches them recursively.
2. Keep deployment dates and reviewed starts unchanged for ongoing deployments. Update the private [deployment CSV](deployment_metadata.md) when a point dendrometer is installed, moved, replaced or removed. Review the figure settings beside the plots in `03a_` and `04b_`, and `merge_period` in `05b_` if merging. Revisit the study streams and dates at the end of `01c_` to include new coverage.
3. Start a fresh R session and run `01a_`, `01b_`, `01c_` and `02b_` in order, reviewing identity decisions, deployment assignments, flags, missing measurements and missing timestamps. Changed inputs can invalidate saved provenance approvals. Stop after `02b_` for package-input handoff.
4. Rerun the chosen processing route for processed results. For reviewed treenetproc, inspect the rebuilt L2 and recheck correction dates, IDs and reasons before applying the CSV in the manual-corrections section of `03a_`; rerun its registry-reading chunk after editing. Complete the export section before `05b_` and confirm the selected dated export when several are present.

New downloads can change earlier reconciled or processed values. Review the retained histories used for processing, including earlier readings that affect later running maxima, growth and TWD. Preserve previous correction decisions with their original run and review their applicability to the rebuilt record.

## Reruns

Project-defined R names use lowercase. Precleaned data format version 3 records that `01b_` applied the flag selection before reconciliation. For an older precleaned data format or a series manifest missing `errflag_keep`, rerun `01b_`, `01c_` and `02b_`. Package input format version 7 writes the single long treenetproc table. Rerun `02b_` to replace older package inputs when the precleaned data are current. Native package names and fields such as dendRoAnalyst's `Time` retain their required spelling. Internal package-list keys are `treenetproc`, `dendroanalyst`, and `dendrometer`. The shared mapping preserves package names and subfolders.

`02b_` writes `input_settings.csv`, `checkpoint_checksums.csv`, coverage, and copies of both manifests and precleaning status. The processing notebooks reject stale inputs. The cleaning and corrections sections of `03a_` use the series with current observations listed in `export_coverage.csv`. Its combined CSV uses the successful files recorded in the matching reviewed batch. Rerun the chosen route in order after changing selection, and review any treenetproc correction registry for the new record.

| Change | Rerun |
|---|---|
| New/revised TOMST downloads, input folder or point dendrometer roster in the deployment CSV | `01a_` onward, reviewing each handoff |
| Deployment dates or reviewed starts, with the same sensor roster | `01b_` onward |
| `project_tz` | `01b_` onward because deployment dates use the local clock |
| Retained error flags (`errflag_keep`) | `01b_` onward |
| `package_outputs` in `02a_edit_data_selection.Rmd` | `02b_` |
| `process_series` or `process_period` in `02a_edit_data_selection.Rmd` | Save the settings, then rerun `01c_` with the [new series and time frame](../01c_qaqc_precleaning.Rmd#finish-qc-and-choose-the-study-data), then `02b_` and the chosen processing routes. |
| `project_start_date` | `01b_` onward. Repeat site-wide QC for the new span. |
| Instrument recording interval (`expected_raw_sampling_interval_minutes`) | `01b_` for deployment completeness, `01c_` for the site-wide gap table and `02b_` for the dendrometeR grid. If `reso` still follows this setting, also rerun treenetproc processing. |
| `reso` | Rerun `03a_` onward for the reviewed treenetproc route and `04b_` if using the comparison. |
| L2 cleaning settings in `02c_edit_package_settings.Rmd` | Run `treenetproc-settings`, then rerun [automatic cleaning](../03a_treenetproc.Rmd#automatic-cleaning). Review the new L2 and recheck any manual corrections. Rerun `04b_` to compare the newly reviewed results. |
| Season threshold (`grow_seas_tol`) in `02c_edit_package_settings.Rmd` | In `03a_`, load the saved series with `setup`, `treenetproc-settings` and `read-reviewed-export`, then run `growing-season`. [Optional season estimates](../03a_treenetproc.Rmd#estimate-season-timing) |
| Correction CSV | Reload the registry and rerun corrections in `03a_`, then rerun `04b_` for the comparison. For `05b_`, also refresh the `03a_` combined export. |
| `fill_dendroanalyst_gaps` or `fill_dendrometer_gaps` in `02c_edit_package_settings.Rmd` | Rerun the package notebook whose setting changed, then `04b_` if comparing results. |
| Figure selections or presentation only | Reload current inputs and rerun the affected plot chunks |
| FLUXNET input file | Reload settings and weather for the optional `01c_` view. Rerun `05b_` for a new reviewed merge. |
| `merge_reso`, interval anchor, `fluxnet_columns` or `merge_period` only | `05b_`, using the current reviewed dendrometer export |

`focus_doy_window` selects the optional seasonal view in `03a_`.
