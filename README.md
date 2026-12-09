# pd2env

pd2env is a configurable analytical workflow for quality control and processing of TOMST point dendrometer data and integration with co-located environmental observations, with the goal of reproducible data processing.

The main workflow ends in `04_`, which compares saved zero-growth and stem-cycle results from three independent package routes. An optional `05b_` stage joins reviewed treenetproc data to environmental observations. 

## Start here

Install R 4.5.2 and RStudio Desktop if you do not already have them on your machine. Start each full run in a fresh R session.

1. On the project's GitHub page, click **Code → Download ZIP**. Extract the ZIP file to a folder on your computer.
2. In the extracted folder, double-click `pd2env.Rproj` to open the project in RStudio, then [restore the packages](#r-package-environment). When you open `pd2env.Rproj` in RStudio, startup creates any missing private settings notebooks in the main project folder using the [public starters](templates/). For the steps below, edit and save the notebooks in the main project folder. 
3. Put original TOMST `data_` files and supporting download records under the same `raw_dendro_dir` parent; subfolders are searched recursively. Edit your private copy of the [deployment CSV template](templates/deployment_metadata.csv).
4. Edit and save the private copy `00a_edit_site_settings.Rmd`, then run [00b Load and Check Settings](00b_load_and_check_settings.Rmd). You do not need to knit `00a_` for the workflow to read the settings.
5. Run `01a_` to review and select downloads, `01b_` to reconcile readings and assign them to deployments, and `01c_` to review the data for each tree and organ.
6. In `02a_`, choose your series, dates and package formats. Save those choices, then run `02b_` to export the package inputs. You can stop here if you only need the files. To process them through one or more packages, edit the package settings in `02c_` and follow [Choose what to run next](#choose-what-to-run-next) to open the matching `03_` notebook for each package you selected.

Keep your site’s inputs in the Git-ignored `data/` folder or outside the project, and set their paths in the private settings notebooks in the project root. Put original TOMST `data_*` files and their supporting download records under the same `raw_dendro_dir`. They can be in separate subfolders because the workflow searches recursively. It creates the numbered output folders as it runs.

When you share the project on GitHub, your data, private settings, correction records, and results stay on your computer. The repository includes starter files in `templates/` so others can set up the workflow for their own sites.

| Input | Source | Required vs optional | Purpose and format | Used by |
|---|---|---|---|---|
| `data_<SN>_YYYY_MM_DD.csv` | Original TOMST Lolly export | Required | Eight-digit serial number and download date, with an optional numeric suffix. Headerless, semicolon-delimited fields in order: index, UTC timestamp, time-zone code, T1, T2, T3, displacement, sensor code, error flag. Displacement is in µm and T1 in °C. | `01a_`–`01c_`, then all three packages |
| `command_*` and `binary_*` | TOMST download records | Optional, important for identity QC | `01a_` can match ordered readings to a download block and its sensor identifiers. Missing evidence can leave an export unconfirmed. Conflicting evidence affecting selection requires review. | `01a_` |
| `logsave.csv` and other supporting records | TOMST save log and original download folder | Optional provenance | The save log records filenames, save events, and reported row and byte counts. Other supporting files are inventoried and checksummed. A save event alone does not verify sensor identity or transfer completeness. | `01a_` |
| Site deployment CSV | Site field records and `templates/deployment_metadata.csv` | Required from `01b_`. Optional for an `01a_`-only inspection. | One row per physical deployment, with all eight mapped headers. Supply `sensor_sn` as text, `tree_id`, `organ`, and `install_date`. Enter `removal_date` for ended deployments. `use_from` can delay the usable start. Dates default to `YYYY-MM-DD`. | `00b_` validates, `01a_` scopes selection, `01b_` assigns readings |
| `dbh` and `dbh_date` in the deployment CSV | Dated field measurement of diameter at breast height | Headers required. Values optional and supplied together. | A positive diameter in the configured unit, default cm. The workflow validates and retains it for downstream analysis. Extra columns such as `species` or `notes` are outside the mapped processing fields. | `00b_` and deployment manifests |
| Private `00a_`, `02a_`, and `02c_` settings | Project-root copies of the starters in `templates/` | Required by the stages that load them. Many settings have defaults. | Set the site ID, fixed standard-time UTC offset, and input paths. Check recording cadence (default 15 min) and retained error flags (default `c(0)`). Select series, dates, formats, and package options. Standalone routes allow full records. `04_` requires a common start and end and all three formats. | `00b_`–`04_` |
| Download decisions and `dendro_corrections.csv` | Reviewer, using download evidence, traces, and field notes where available | Decisions required for open file-selection conflicts. Correction entries optional. | `01a_` saves approved decisions for reuse. `03a_` creates a header-only correction CSV if absent. An approved edit records `series`, `type`, `date_start`, `date_end`, and `reason`. | `01a_` to `01b_`, and `03a_` |
| Half-hourly FLUXNET CSV, typically `*_FLUXMET_HH_*.csv` | Co-located AmeriFlux/FLUXNET tower product | Optional through `04_`. Required for `05b_`. | Set `fluxnet_input_file` to the CSV **filename**. Supply `TIMESTAMP_START` and `TIMESTAMP_END` as `YYYYMMDDHHMM` in fixed local standard time, with unique, increasing 30-minute intervals. | `01c_`, optional `03b_` and `03c_` weather views, `05b_` |
| Weather measurements and QC columns in that CSV | Same tower product | Required for the corresponding measured weather result | Precipitation `P_F` or `P` (mm per half-hour) feeds `01c_`, `03b_`, and `03c_`. Air temperature `TA_F` or `TA` (°C) feeds `01c_` and `03b_`. `03b_` also uses vapor pressure deficit `VPD_F` or `VPD` (hPa) and `RH` (%). The first three need matching `_QC = 0`. `RH` accepts 0–100 and requires `RH_QC = 0` when that column exists. | `01c_`, `03b_`, `03c_` |
| Merge columns and private `05a_` settings | Same tower CSV and the merge settings starter | Required for the chosen `05b_` merge | The default subset requires `VPD_F`, `TA_F`, `P_F`, `SW_IN_F` (incoming shortwave radiation), `TS_F_MDS_1` (soil temperature), `SWC_F_MDS_1` (soil water content), `GPP_DT_VUT_REF` (gross primary productivity), and `NEE_VUT_REF` (net ecosystem exchange). An explicit `fluxnet_columns` selection uses the named columns instead. The merge preserves source units. | `05b_` and its Python merge script |
| Reviewed readings and package input files | Generated by `01a_`–`02b_` | Required generated inputs | Keep the resolved downloads and manifest, tree/organ series, `01c_precleaned/` checkpoint, and `02_package_inputs/` settings, checksums, coverage, and status files. Each `03_` reads its package’s `inputs.rds`: treenetproc uses long displacement (µm) and T1 (°C), dendRoAnalyst uses wide displacement (mm) with `Time`, and dendrometeR uses regular wide displacement (µm) with timestamp row names. | `01b_`–`03c_` |
| Saved package results and export metadata | Generated by the `03_` notebooks | Required for the selected endpoint | `04_` reads the reviewed treenetproc batch and per-series L2 files, both dendRoAnalyst results, and the dendrometeR result for the same selection. `05b_` reads the latest dated `combined_dendro_data_YYYY_MM_DD.csv` and its matching `_metadata.csv` from `03d_dendro_output/`. | `04_` or `05b_` |

Optional field notes can support manual corrections, and the tower’s BIFVARINFO_HH file can help verify measurement heights and units. All three packages calculate growth without tower data. The default 05b_ merge requires carbon flux and soil measurement columns and includes them in the export for downstream analysis.

Each stage opens with instructions for running it in RStudio. In `00b_` through `05b_`, choose **Knit** for a fresh R session and a saved HTML report, or **Run All** to work with the results in your current session. Both execute the stage. Use the green arrow on an individual chunk when the instructions call for a review or decision. You can reopen a saved HTML at any time to read it. Use **Code → Show All Code** to reveal the folded code. [RStudio guide to running code](https://docs.posit.co/ide/user/ide/guide/code/execution.html#computational-documents)

For existing projects, see [adding downloads](docs/precleaned_data.md#later-downloads) and [what to rerun after changes](docs/precleaned_data.md#reruns).

## R package environment

When you open `pd2env.Rproj` in RStudio, `renv` sets up R to use that copy of the project’s packages. The `renv.lock` file lists the packages and versions the workflow uses.

The first time you open a copy of the project, click the **Console** tab in RStudio. Run the first command below and wait for it to finish, then run the second.

```r
renv::restore()
renv::status()
```

`renv::restore()` installs the versions listed in `renv.lock`. `renv::status()` checks whether the installed packages match. Review the results of `renv::status()`. For example, if it reports that a package listed in `renv.lock` is missing, run `renv::restore()` again and allow it to install the package. Then run `renv::status()` to check again. Once the packages match, choose **Session > Restart R** before running the notebooks.

Repeat these commands for each new copy you download, or if an update to your existing copy includes a revised `renv.lock`. You can add data, edit settings, and rerun notebooks in the same copy without repeating this setup.

Python is needed if you use the optional FLUXNET weather views in `01c_`, `03b_`, or `03c_`, or run the environmental merge in `05b_`. See the [project setup guide](docs/project_setup.md#external-tools) for details.

## Shared stages

| Notebook | Purpose |
|---|---|
| [01a Resolve downloads](01a_resolve_same_date_duplicates.Rmd) | Check sensor identities and resolve which downloads to keep when files share a sensor and download date. |
| [01b Merge histories](01b_merge_full_series.Rmd) | Combine readings from each sensor’s downloads and use deployment dates to assign them to the tree and organ measured. |
| [01c QA/QC and preclean](01c_qaqc_precleaning.Rmd) | Review displacement, temperature, error flags, and gaps across the site. Save the reviewed readings for each series across its full record. |
| [02a Edit data selection](templates/02a_edit_data_selection.Rmd) | In your private copy, choose which series, dates, and package formats to export. |
| [02b Format package inputs](02b_format_package_inputs.Rmd) | Export the selected readings in the format each chosen package needs. Stop here if you only need the input files. |
| [02c Edit package settings](templates/02c_edit_package_settings.Rmd) | Before running a package notebook, review its processing and plot settings in your private copy. Save any changes. |

The `02a_` and `02c_` links show the public starter templates. Edit the copies in your main project folder.

Each stage creates its output folders as needed. See [generated folders and their contents](docs/output_folders.md).

## Choose what to run next

After reviewing all series in `01c_`, choose your series, dates, and package formats in your private `02a_edit_data_selection.Rmd`. Run `02b_` to export the inputs. You can stop after the export or run one or more of the three package routes.

To use `04_`, select all three formats in `02a_`, enter a shared start and end date, and run all three packages on the selected series. `04_` compares treenetproc with dendRoAnalyst for zero growth and dendRoAnalyst with dendrometeR for stem cycles.

Before running a package notebook, review the processing and plot settings in your private `02c_edit_package_settings.Rmd`. By default, pd2env enables each package’s own gap-filling method. If your study spans two growing seasons and the intervening winter, check the gaps in `01c_`. The dendrometeR method is designed for short gaps within one growing season.

| Route | Notebook and result |
|---|---|
| treenetproc | [03a](03a_treenetproc.Rmd) aligns and cleans readings at the instrument’s recording interval by default. Review the results and apply any manual corrections. The [reviewed history plot](03a_treenetproc.Rmd#read-the-reviewed-history-across-years) shows how the package tracks growth across January 1. |
| dendRoAnalyst | [03b](03b_dendRoAnalyst.Rmd) uses spline interpolation by default before running its zero-growth and stem-cycle analyses. It saves the results of both. |
| dendrometeR | [03c](03c_dendrometeR.Rmd) identifies stem-cycle phases and saves the phases and cycle statistics. |
| Final method comparison | [04 Compare growth](04_compare_growth.Rmd) uses the saved results from all three `03_` notebooks to produce comparison tables and figures. |
| Optional environmental merge | Run `03a_` through export, review your private [05a merge settings](templates/05a_edit_merge_settings.Rmd), then run [05b Merge environmental data](05b_merge_environmental_data.Rmd) to join the reviewed readings to FLUXNET data. |

Each package notebook ends with optional analyses and demonstrations that **Knit** skips. Run individual chunks in RStudio for [treenetproc growing-season estimates and figures](03a_treenetproc.Rmd#optional-analyses), [dendRoAnalyst weather summaries for each phase](03b_dendRoAnalyst.Rmd#phase-weather), or [tower precipitation alongside dendrometeR readings](03c_dendrometeR.Rmd#precipitation-context).

For the optional merge, `merge_reso` selects existing dendrometer readings on the hour and half-hour by default (`30` minutes), or only on the hour (`60` minutes). The merge copies those values directly and preserves the full-resolution `03a_` export. See [merge inputs and alignment](05b_merge_environmental_data.Rmd#inputs-and-alignment).

## Reference

[Setup and maintenance](docs/project_setup.md) · [Workflow diagrams](docs/workflow.md) · [Generated folders and contents](docs/output_folders.md) · [Deployments and reconciliation](docs/deployment_metadata.md) · [Reviewed readings and export formats](docs/precleaned_data.md) · [Native growth outputs](docs/growth_comparison.md)

## License and reuse

The original pd2env code, notebooks, and documentation are licensed under [GPL-3.0-or-later](LICENSE). Copyright © 2026 Emma Williams and Mike Williams for their respective contributions. The bundled Lato fonts use the [SIL Open Font License 1.1](fonts/OFL.txt), and the `renv` bootstrap uses the [MIT License](renv/LICENSE). External packages and datasets retain their own terms.

## Citation

Cite the version or commit of `pd2env` you used, along with the packages and datasets used in your analysis. See [authors and citation metadata](CITATION.cff).

Example APA-style citation for one commit. Replace the year, commit ID, and link with those for the copy you used.

Williams, E., & Williams, M. (2026). *pd2env* (Commit b8e73e8) [Computer software]. GitHub. https://github.com/ENCWilliams/pd2env/tree/b8e73e8a6670f5110a4367fb4a5f7c8e884ed140
