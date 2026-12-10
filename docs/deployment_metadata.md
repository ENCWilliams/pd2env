# Deployment metadata

The term deployment is used to describe the installation of one point dendrometer on one tree and organ for an interval of time. Each run of this code handles one site, but TOMST point dendrometer downloads typically contain the full history of the device, so if a specific instrument is moved from one tree to another or one site to another, the raw data file contains readings from both deployments. In `00a_edit_site_settings.Rmd`, set `site_id` and point `deployment_metadata_file` at the site's private CSV. [Load and check settings](../00b_load_and_check_settings.Rmd)

Keep one deployment CSV per site. Add a row whenever a point dendrometer is installed, and enter its `removal_date` when the deployment ends. For a move or replacement, retain the completed row and add a new row for the new deployment. If the instrument moves to another site, record the new deployment in that site’s CSV. To analyze only some of the recorded series in the deployment CSV, select them with `process_series` in `02a_`.

## CSV contract

- Use one row per physical deployment of a point dendrometer on a tree and organ. The `site_id` setting in `00a_` applies to every row. If you download readings while the instrument is still on the same tree and organ, keep using the existing deployment row.
- Keep all eight column headers in the [deployment CSV template](../templates/deployment_metadata.csv). If your CSV uses different header names, you can set `deployment_column_map` in `00a_` to match them. It defaults to the header names provided in the template.
- Enter dates as `YYYY-MM-DD`, or set `deployment_date_format` in `00a_` to match the format in your CSV.
- Leave optional values blank or enter `NA`.
- You can add columns for your own reference, such as `species` or `notes`. The workflow reads only the eight mapped columns, so extra columns do not affect processing. Using them in calculations or including them in output tables requires a code change.

| Field | Value |
|---|---|
| `sensor_sn` | Required. Store the point dendrometer serial number as text to preserve leading zeros. |
| `tree_id` | Required. Identifies the tree within this site. |
| `organ` | Required. Identifies the measured part, such as `trunk`, `branch`, `branch - lower`, `root`, etc. |
| `install_date` | Required. Enter the actual installation date for that sensor on that tree. |
| `removal_date` | Enter the actual removal or move date for an ended deployment. Leave ongoing deployments blank. |
| `use_from` | Optional later start for a reviewed settling-in or bad-data period. |
| `dbh` | Optional. Enter a positive, finite diameter at breast height and supply its measurement date in `dbh_date`, or leave both fields blank. Use one unit per run, set by `dbh_unit` in `00a_` (default cm). |
| `dbh_date` | Enter the date the diameter was measured. Rows for the same tree and measurement date must have the same DBH value. The workflow retains the dated measurement for downstream analysis. |

### What `00b_` checks

When `00b_` reads the deployment CSV, it checks required values, deployment dates, and the dates when readings become usable. It stops if one sensor has overlapping deployments or if two sensors are assigned to the same tree and organ on the same date. The message lists the affected rows, sensor serial numbers, and a date when the deployments overlap. Row 1 is the first row after the header.

If `00b_` reports an overlap, check what happened in the field:

- **An instrument was moved or replaced.** Check the removal date on the old row and the installation date on the new row. Correct either date if it differs from the field record.
- **Two instruments were measuring different positions at the same time.** Give each position its own `organ` label. For example, if two point dendrometers measured different branches of the same tree, use `branch - east` and `branch - west`.

## Date boundaries and `use_from`

Deployment dates are calendar dates in the site’s fixed time zone (`project_tz`).

- **First usable date.** With the default `floor_offset_days = 1`, readings become usable at local midnight on the day after installation. Set `use_from` to a later date if you would like to drop data for a certain amount of time after installation. The resulting first usable date is called `effective_start`.
- **Last usable date.** The `removal_date` is the first day excluded from that deployment. For example, if you remove an instrument on June 10, June 9 is the last day whose readings can be assigned to that deployment.

`01a_` uses the full downloads to check sensor identity and select files. `01b_` then uses the dates in this order:

1. **Set the site-wide start.** Begin measurement checks at local midnight on the earliest `effective_start` in the site’s deployment records. If you set `project_start_date` in `00a_`, use that date instead.
2. **Filter each download before comparing duplicate readings.** Exclude readings before that sensor’s earliest usable local date at the site. Then exclude readings whose UTC date is later than the file’s download date.
3. **Assign readings to deployments.** After reconciling each sensor’s history, use its deployment dates to assign each retained reading to the tree and organ it measured at that time.

### Example: Moving one sensor and replacing it with another

```csv
sensor_sn,tree_id,organ,install_date,removal_date,use_from,dbh,dbh_date
sensor_A,tree_01,trunk,2025-04-01,2025-09-15,,42.3,2025-04-01
sensor_A,tree_07,trunk,2025-09-15,,,35.8,2025-08-20
sensor_B,tree_01,trunk,2025-09-15,,2025-09-20,,
```

On September 15, sensor A moves from tree 01 to tree 07, and sensor B takes its place on tree 01. September 14 is the last usable day for sensor A on tree 01. With the default one-day wait, sensor A’s readings on tree 07 are eligible starting September 16. Sensor B’s use_from date delays its start until September 20. In your CSV, replace sensor_A and sensor_B with the instruments’ eight-digit serial numbers.

## Point dendrometer, tree, and processing-series identity

A series follows one measured position on one tree. If a replacement point dendrometer takes over at that position, its readings continue the same series. In the example above, sensors A and B both contribute to `tree_01t` because each measured the trunk of `tree_01` during a different deployment.

`01a_` checks sensor identity and selects downloads. `01b_` reconciles each sensor’s readings, then uses its serial number and the local date of each reading to find the matching deployment. This allows one download to contain readings from more than one tree or position. The saved records identify which sensor and deployment supplied each reading.

The series ID combines a filename-safe version of `tree_id` with a code for the measured organ or position. The full `organ` label stays in the deployment metadata and reviewed readings.

| `organ` in the deployment CSV | Code | Series ID for `tree_01` |
|---|---|---|
| `trunk` | `t` | `tree_01t` |
| `branch` | `b` | `tree_01b` |
| `branch - lower` or `bl` | `bl` | `tree_01bl` |
| `branch - upper` or `bu` | `bu` | `tree_01bu` |
| `branch - east` | `b-east` | `tree_01b-east` |
| `trunk - west` | `t-west` | `tree_01t-west` |

- Use the same `tree_id` and `organ` label every time you record a deployment at the same position, including when you replace a sensor.
- For lower and upper branches, the code recognizes differences in capitalization, spaces, hyphens, and underscores. For example, `branch_lower` and `bl` both produce `tree_01bl`. Choose one spelling and use it consistently for that position.
- For other named positions, use `branch - position` or `trunk - position` to keep the position in the series ID. Other organ labels use their first lowercase letter as the code.
- `00b_` stops if different tree or organ labels produce the same series ID. For example, using `branch_lower` on one deployment row and `bl` on another for the same tree triggers this check. Tree IDs that differ only in capitalization can also produce a conflict.

### Choose series for an analysis

After `01c_`, set `process_series` in your private `02a_edit_data_selection.Rmd` to the series IDs you want to analyze (or leave it `NULL` for all reviewed series), then run `02b_` to export your selection. [Package-input selection](precleaned_data.md#package-formatting)

If you add or update a deployment, rerun `00b_` through `01c_` before exporting again. [What to rerun after changes](precleaned_data.md#reruns)

## Download identity and file selection (01a)

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 01a · Verify and select downloads
    evidence["Check download records, same-date files and sensor histories"] --> open{"Open case?"}
    open -->|Filename sensor| sensor["Check this file’s sensor number<br/>Approve it or exclude the file"]
    open -->|Same-date files| group["Compare readings and lost coverage<br/>Keep one file or exclude the group"]
    sensor --> choice{"Save?"}
    group --> choice
    choice -->|0 · Defer| open
    choice -->|Confirm| review["Save the decision and update the menu"]
    review --> open
    open -->|None| save["Complete the<br/>01b manifest"]:::out
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

Clear selections can be copied while other cases are open. The manifest stays empty until all required decisions are settled. [TOMST file format and download selection](../01a_resolve_same_date_duplicates.Rmd#inventory) · [Reconciling readings across downloads](../01b_merge_full_series.Rmd#select-the-starting-download)

## Reports to review

`01a_` writes stable report names so R review links remain usable. The Markdown report and CSV tables come from the same results. Later stages retain their existing prefix/date settings. Empty tables are written with headers.

For the contents and purpose of each file in `01a_resolution_reports/`, see the [download review file guide](output_folders.md#download-review-files).

| Stage | Reports |
|---|---|
| `01a_` report | `file_provenance_report.md` contains the full evidence. The notebook shows the open decisions and manifest status and links to the report. |
| `01a_` identity and content | `empty_files_log.csv`, `identical_files_log.csv`, `file_identity_log.csv`, `downloaded_content_matches.csv`, `source_row_examples.csv` |
| `01a_` review and selection | `same_date_resolution_log.csv`, `other_date_comparisons.csv`, `review_cases.csv`, `review_decisions.csv`, `selected_file_copies.csv` |
| `01b_` row exclusions and loss by sensor | `source_filter_log.csv`, `timestamp_exclusion_log.csv`, `deployment_exclusion_log.csv`, `dropped_reading_ranges.csv`, `dropped_reading_percentages.csv` |
| `01b_` optional before-and-after flag comparison per download (run the final two chunks) | `flag_filter_comparison.csv` |
| `01b_` starting downloads, recovered times and tie review | `download_reconciliation_summary.csv`, `recovered_intervals.csv`, `pooled_reading_conflicts.csv`, `file_order_review.rds` |
| `01b_` resolution and assignment | `merge_resolution_log.csv`, `series_observation_provenance.csv`, `series_timestamp_conflicts.csv` |

`01b_` writes one measurement file per processing series and a `series_manifest.csv` for QA/QC. [Precleaned data](precleaned_data.md)
