# pd2env

pd2env is a configurable analytical workflow for quality control and processing of TOMST point dendrometer data and integration with co-located environmental observations, with the goal of reproducible data processing.

The main workflow ends in `04_`, which compares saved zero-growth and stem-cycle results from three independent package routes. An optional `05b_` stage joins reviewed `treenetproc` data to environmental observations. 

## Start here

Install R 4.5.2 and RStudio Desktop if you do not already have them on your machine. Start each full run in a fresh R session.

1. On the project's GitHub page, click **Code → Download ZIP**. Extract the ZIP file to a folder on your computer.
2. In the extracted folder, double-click `pd2env.Rproj` to open the project in RStudio, then [restore the packages](#r-package-environment). When you open `pd2env.Rproj` in RStudio, startup creates any missing private settings notebooks in the main project folder using the [public starters](templates/). For the steps below, edit and save the notebooks in the main project folder.
3. Gather the [files and site information to supply](#files-and-site-information-to-supply). Keep original TOMST downloads and their supporting records under the same `raw_dendro_dir`. They can be in separate subfolders because `01a_` searches them recursively. Complete your private copy of the [deployment CSV template](templates/deployment_metadata.csv).
4. Edit and save the private copy `00a_edit_site_settings.Rmd`, then run [00b Load and Check Settings](00b_load_and_check_settings.Rmd). You do not need to knit `00a_` for the workflow to read the settings.
5. Run `01a_` to review and select downloads, `01b_` to reconcile readings and assign them to deployments, and `01c_` to review the data for each tree and organ.
6. In `02a_`, choose your series, dates and package formats. Save those choices, then run `02b_` to export the package inputs. You can stop here if you only need the files. To process them through one or more packages, edit the package settings in `02c_` and follow [Choose what to run next](#choose-what-to-run-next) to open the matching `03_` notebook for each package you selected.

### Files and site information to supply

Keep your site’s inputs in the Git-ignored `data/` folder or outside the project, and set their paths in your private `00a_edit_site_settings.Rmd` in the project root. The workflow searches the TOMST download folder recursively and creates the numbered output folders as it runs.

When you share the project on GitHub, your data, private settings, correction records, and results stay on your computer. The repository includes starter files in `templates/` so others can set up the workflow for their own sites.

| Input | When it’s needed | What to supply |
|---|---|---|
| Original TOMST Lolly downloads | Required. `01a_` reads the originals and `01b_` reads the selected copies. | Original `data_<SN>_YYYY_MM_DD.csv` files. Keep the eight-digit sensor serial number, download date, and any numeric suffix in each filename. |
| Supporting TOMST download records | Optional for `01a_`, but valuable for checking sensor identity and tracing file saves. | Any available `command_*`, `binary_*`, and `logsave.csv` files. Keep them under the same `raw_dendro_dir` as the measurements. Separate subfolders are fine. |
| Site and instrument settings | Required for site setup. The recording interval defaults to 15 minutes. | In private `00a_`, enter the site ID and the site’s fixed standard-time offset from UTC. Check that the recording interval matches the instrument. |
| Site deployment CSV from field records | Required from `01b_`. Optional if you are only inspecting downloads in `01a_`. | A private copy of the [deployment CSV template](templates/deployment_metadata.csv), with one row per physical deployment linking a sensor to a tree, organ, and dates. |
| Half-hourly AmeriFlux/FLUXNET tower CSV | Optional through `04_`. Required for the weather views in `01c_`, `03b_`, and `03c_`, and for the `05b_` merge. | The co-located tower file, typically `*_FLUXMET_HH_*.csv`. Set `fluxnet_input_file` in `00a_` to its path, including the filename. Keep `TIMESTAMP_START` and `TIMESTAMP_END` in `YYYYMMDDHHMM` format for unique, increasing half-hour intervals in fixed local standard time. |

**Lolly software versions.** pd2env was developed using point dendrometer downloads from Old Lolly, TOMST’s original Windows application. Compatibility with downloads from the newer TOMST Lolly application has yet to be verified. As of December 9, 2026, TOMST lists Old Lolly as unsupported and says it will be incompatible with the datalogger firmware planned for early 2027. [TOMST software notice](https://tomst.com/software/)

**TOMST measurement format.** The original CSV format has no header. Its nine semicolon-delimited fields, in order, are index, UTC timestamp, time-zone code, T1, T2, T3, displacement, sensor code, and error flag. Displacement is in micrometers (µm) and T1 is in degrees Celsius (°C).

**Deployment CSV fields.** Keep all eight headers, even when optional values are missing. Dates default to `YYYY-MM-DD`. For optional values, leave the cell blank or enter `NA`.

- `sensor_sn`, `tree_id`, `organ`, `install_date` — Required on every row. Store the sensor serial number as text to preserve leading zeros.
- `removal_date` — Enter the date the sensor was removed or moved. Leave it blank for an ongoing deployment.
- `use_from` — Enter a date to delay the usable start for this deployment. If left blank, the default start is the day after installation.
- `dbh`, `dbh_date` — Optional diameter at breast height and its measurement date, retained for downstream analysis. Supply both or leave both blank. Use a positive diameter in the configured unit (default cm).

**Tower variables for weather QC.** `01c_` uses precipitation (`P_F` or `P`, mm per half-hour) and air temperature (`TA_F` or `TA`, °C) to review the sensor traces. `03b_` uses those variables and can also summarize vapor pressure deficit (`VPD_F` or `VPD`, hPa) and relative humidity (`RH`, %). `03c_` uses precipitation. The weather views treat precipitation, air temperature, and vapor pressure deficit as measured when the corresponding `_QC` value is `0`. Relative humidity must be within 0–100% and have `RH_QC = 0` if that column exists. For frost screening, `treenetproc` uses the point dendrometer’s own T1.

**Tower variables for the merge.** The default `05b_` merge requires eight columns in the same CSV. These are `TA_F`, `P_F`, `VPD_F`, `SW_IN_F` (incoming shortwave radiation), `TS_F_MDS_1` (soil temperature), `SWC_F_MDS_1` (soil water content), `GPP_DT_VUT_REF` (gross primary productivity), and `NEE_VUT_REF` (net ecosystem exchange). The merge includes these variables in the export for downstream analysis. To use a different set of variables, list the columns in `fluxnet_columns` in your private `05a_` settings. Both timestamp columns are always required.

### Running the notebooks in RStudio

Each stage opens with instructions for running it in RStudio. In `00b_` through `05b_`, choose **Knit** for a fresh R session and a saved HTML report, or **Run All** to work with the results in your current session. Both execute the stage. Use the green arrow on an individual chunk when the instructions call for a review or decision. You can reopen a saved HTML at any time to read it. Use **Code → Show All Code** to reveal the folded code. [RStudio guide to running code](https://docs.posit.co/ide/user/ide/guide/code/execution.html#computational-documents)

For existing projects, see [adding downloads](guides/precleaned_data_and_package_inputs.md#later-downloads) and [what to rerun after changes](guides/precleaned_data_and_package_inputs.md#reruns).


## R package environment

When you open `pd2env.Rproj` in RStudio, `renv` sets up R to use that copy of the project’s packages. The `renv.lock` file lists the packages and versions the workflow uses.

The first time you open a copy of the project, click the **Console** tab in RStudio. Run the first command below and wait for it to finish, then run the second.

```r
renv::restore()
renv::status()
```

`renv::restore()` installs the versions listed in `renv.lock`. `renv::status()` checks whether the installed packages match. Review the results of `renv::status()`. For example, if it reports that a package listed in `renv.lock` is missing, run `renv::restore()` again and allow it to install the package. Then run `renv::status()` to check again. Once the packages match, choose **Session > Restart R** before running the notebooks.

Repeat these commands for each new copy you download, or if an update to your existing copy includes a revised `renv.lock`. You can add data, edit settings, and rerun notebooks in the same copy without repeating this setup.

Python is needed if you use the optional FLUXNET weather views in `01c_`, `03b_`, or `03c_`, or run the environmental merge in `05b_`. See the [project setup guide](guides/project_setup.md#external-tools) for details.

## Using the pd2env stages

### How pd2env prepares the package inputs

After site setup in `00a_` and `00b_`, stages `01a_`–`01c_` turn the original TOMST downloads into reviewed readings for each tree and organ. In `02a_`, you choose the series, dates, and package formats. `02b_` then uses those same reviewed readings to create a separate input for each selected package.

| Notebook | Purpose |
|---|---|
| [01a Resolve downloads](01a_resolve_same_date_duplicates.Rmd) | Check sensor identities and decide which downloads to keep when files share a sensor and download date. |
| [01b Merge histories](01b_merge_full_series.Rmd) | Combine readings from each sensor’s downloads and use deployment dates to assign them to the tree and organ measured. |
| [01c QA/QC and preclean](01c_qaqc_precleaning.Rmd) | Review displacement, temperature, error flags, and gaps across the site. Save each reviewed series across its full record. |
| [02a Edit data selection](templates/02a_edit_data_selection.Rmd) | Choose which series, dates, and package formats to export. |
| [02b Format package inputs](02b_format_package_inputs.Rmd) | Export the selected readings in the format each chosen package needs. Stop here if you only need the input files. |
| [02c Edit package settings](templates/02c_edit_package_settings.Rmd) | If you plan to run a package, review its processing and plot settings and save any changes. |

The `02a_` and `02c_` links show the public starter templates. Edit and save the private copies in your main project folder. Each stage creates its output folders as needed. See [generated folders and their contents](guides/output_folders.md).

### Choose what to run next

You can run any of the three package notebooks independently. For the `04_` comparison, select all three package formats and a common start and end date in `02a_`, then run `02b_` and all three package notebooks. For the optional environmental merge, you need the reviewed `03a_` export and a half-hourly FLUXNET file.

| Route | Notebook and result |
|---|---|
| `treenetproc` | [03a](03a_treenetproc.Rmd) aligns and cleans the readings and exports reviewed series with growth and tree water deficit estimates. |
| `dendRoAnalyst` | [03b](03b_dendRoAnalyst.Rmd) saves growth and tree water deficit estimates from its zero-growth analysis and phase magnitudes from its stem-cycle analysis. |
| `dendrometeR` | [03c](03c_dendrometeR.Rmd) identifies stem-cycle phases and saves their timing and cycle statistics. |
| Final method comparison | [04 Compare growth](04_compare_growth.Rmd) produces tables and figures comparing `treenetproc` with `dendRoAnalyst` for zero growth and `dendRoAnalyst` with `dendrometeR` for stem cycles. |
| Optional environmental merge | [05b Merge environmental data](05b_merge_environmental_data.Rmd) joins the reviewed `03a_` export to half-hourly FLUXNET tower observations and saves the merged tables. |

By default, pd2env enables each package’s own gap-filling method. If your study spans two growing seasons and the intervening winter, review the gaps in `01c_` before choosing your study dates. The `dendrometeR` method is designed for short gaps within one growing season.

Each package notebook ends with optional analyses and demonstrations that **Knit** skips. Run individual chunks in RStudio for `treenetproc` [growing-season estimates and figures](03a_treenetproc.Rmd#optional-analyses), `dendRoAnalyst` [weather summaries for each phase](03b_dendRoAnalyst.Rmd#phase-weather), or [tower precipitation alongside the readings](03c_dendrometeR.Rmd#precipitation-context) in `dendrometeR`.

For the optional merge, `merge_reso` selects existing dendrometer readings on the hour and half-hour by default (`30` minutes), or only on the hour (`60` minutes). The merge copies those values directly and preserves the full-resolution `03a_` export. See [merge inputs and alignment](05b_merge_environmental_data.Rmd#inputs-and-alignment).

## Reference

[Setup and maintenance](guides/project_setup.md) · [Workflow diagrams](guides/workflow_diagrams.md) · [Generated folders and contents](guides/output_folders.md) · [Deployments and reconciliation](guides/deployment_metadata.md) · [Reviewed readings and export formats](guides/precleaned_data_and_package_inputs.md) · [Native growth outputs](guides/growth_comparison.md)

## License and reuse

The original pd2env code, notebooks, and documentation are licensed under [GPL-3.0-or-later](LICENSE). Copyright © 2026 Emma Williams and Mike Williams for their respective contributions. The `renv` bootstrap uses the [MIT License](renv/LICENSE). External packages and datasets retain their own terms.

## Citation

Cite the version or commit of `pd2env` you used, along with the packages and datasets used in your analysis. See [authors and citation metadata](CITATION.cff).

Example APA-style citation for one commit. Replace the year, commit ID, and link with those for the copy you used.

Williams, E., & Williams, M. (2026). *pd2env* (Commit b8e73e8) [Computer software]. GitHub. https://github.com/ENCWilliams/pd2env/tree/b8e73e8a6670f5110a4367fb4a5f7c8e884ed140
