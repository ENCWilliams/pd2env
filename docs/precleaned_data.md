# Shared precleaned data

`01c_` checks the files listed in `01b_`'s `series_manifest.csv`. Structural findings are
for review. To exclude a complete series, enter its exact ID in `series_to_exclude` in `00_`
and rerun `01c_` from **Reviewed series exclusions**. Unknown IDs stop the step before
copying or checkpointing.

## Checkpoint

`precleaned_dir` defaults to `01c_precleaned/`.

| File | Contents |
|---|---|
| `precleaned_data.rds`, `precleaned_data.csv` | Long observations with typed R timestamps or explicit fixed-offset CSV timestamps |
| `precleaning_settings.csv` | Format version, site, timezone, and flag and zero policies |
| `precleaning_status.csv` | Row counts and status by series, including empty or failed series |
| `series_manifest.csv`, `deployment_manifest.csv` | Series identity and deployment metadata |

The observation columns are `series_id`, `site_id`, `tree_id`, `organ`, `ts`, `value`,
`temperature`, and `errflag`. `value` is in micrometres and `temperature` is TOMST T1 in
degrees Celsius. The RDS represents the original UTC instants in `project_tz`.

- `errflag_keep` defaults to `c(0, 34, 151)`. The diagnostic plot compares all rows with
  zero-flag rows. Structural QC recognizes `0, 1, 34, 151`. These checks and retention
  settings serve different purposes.
- `drop_zero_values` defaults to `FALSE`. When enabled, dendrometer zeros become `NA`. Rows
  missing both dendrometer and temperature are dropped.
- Status counts start after timestamp QC and duplicate collapse. Earlier exclusions and
  expected raw coverage are in the `01b_` reports.
- The checkpoint keeps observed times and source units. Package gridding and scientific
  processing happen later.

Report names use `report_prefix` and `add_date_suffix`. Data, manifest, checkpoint, and
package input names stay fixed.

## Package formatting

Set `package_outputs` in `00_`, then run `02_`. All three formats are selected by default.
The workflow can create these exports using its shared R dependencies. Outputs go to
`package_input_dir` (default `02_package_inputs/`).

| Subfolder | Files | Shape and units |
|---|---|---|
| `treenetproc/` | `inputs.rds`, one CSV per series | Named list of per-series wide tables with character `ts`, dendrometer values in micrometres, and `_temp` in degrees Celsius |
| `dendRoAnalyst/` | `inputs.rds`, `inputs.csv` | Wide table with `Time` first, dendrometer values divided by 1,000 to millimetres |
| `dendrometeR/` | `inputs.rds`, `inputs.csv` | Numeric wide table in micrometres with timestamp row names, stored as the first CSV column |

All clock labels use `project_tz` and include seconds. treenetproc keeps each series'
observed timestamps. dendRoAnalyst keeps the union of observed timestamps. dendrometeR
inserts `NA` rows at the configured raw cadence from the first to last retained timestamp
across series. Off-grid timestamps stop that export. Only treenetproc receives temperature.

Exports preserve measurement gaps and the full retained period. Empty or failed series
remain in manifests and coverage reports. `input_settings.csv` identifies the current export
selection. Use `export_coverage.csv` to identify current nonempty treenetproc CSVs, since
earlier files may still exist. Coverage counts describe retained data.

### Reading the exports

- **treenetproc 0.1.4.** `03a_` passes local clock strings and the fixed timezone to
  `proc_L1()`, which creates the `reso` grid. Constant or all-missing channels may be
  dropped. Review a missing T1 warning before L2 can use sample frost temperatures. Series
  names `ts`, `series`, or names containing `temp` or `prec` conflict with this format. Very
  small samples with all unique values can also fail the package's input check.
- **dendRoAnalyst 2.0.0.** Prefer the RDS, which preserves typed `Time` and numeric columns.
  For CSV, read `Time` as text and parse it in `project_tz`. The package reader can
  interpret local clock strings as UTC during type inference.
- **dendrometeR 1.1.1.** Keep numeric columns, regular spacing, and timestamp row names. The
  row labels represent the fixed local clock. The package treats them as GMT for interval
  calculations. `phase_def()` needs gap-free or filled data.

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

## Reruns

Project-defined R names use lowercase. The lowercase `errflag` checkpoint uses
format version 2; package inputs use format version 4. Rerun `01c_` and `02_`
before processing checkpoints or package inputs made with earlier versions.
Native package names and fields such as dendRoAnalyst's `Time` retain their
required spelling. Internal package-list keys are `treenetproc`, `dendroanalyst`,
and `dendrometer`; the shared mapping preserves package names and subfolders.

`02_` writes `input_settings.csv`, `checkpoint_checksums.csv`, coverage, and copies of both
manifests and checkpoint status. The processing notebooks reject stale inputs.

| Change | Rerun |
|---|---|
| `project_tz` | `01b_` onward because deployment dates use the local clock |
| Flag, zero, or series exclusion policy | `01c_`, then `02_` and the chosen processing route |
| `package_outputs` | `02_` |
| Raw sampling interval | `01b_` for raw coverage and `02_` for the dendrometeR grid |
| `reso` | `03a_` onward for the reviewed treenetproc route |

`focus_doy_window` adds a diagnostic view. The gap estimate assigns each gap to the window
containing its ending timestamp.
