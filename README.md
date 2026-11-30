# pd2env

pd2env is a configurable workflow for quality control and processing of TOMST point-dendrometer data and integration with co-located environmental observations.

The main workflow ends in `04b_`, which compares saved zero-growth and stem-cycle results from three independent package routes. An optional `05b_` stage joins reviewed treenetproc data to environmental observations. Reproducible processing is a design aim. Full integration and scientific validation remain pending.

## Start here

Install R 4.5.2 and RStudio Desktop if you need them. Start each full run in a fresh R session.

1. On the project's GitHub page, click **Code → Download ZIP**. Extract the ZIP file to a folder on your computer.
2. In the extracted folder, double-click `pd2env.Rproj` to open the project in RStudio, then [restore the packages](#r-package-environment). Startup creates missing private settings files from the [public starters](templates/).
3. Put original TOMST `data_` files and supporting download records under the same `raw_dendro_dir` parent; subfolders are searched recursively. Fill a private copy of the [deployment CSV template](templates/deployment_metadata.csv).
4. Edit and save the private `00a_edit_site_settings.Rmd`, then run [00b Load and Check Settings](00b_load_and_check_settings.Rmd). You do not need to knit `00a_`.
5. Run the shared stages in order, review their results, then choose a processing route. Stop after `02b_` if you only need package inputs.

Keep private inputs under ignored `data/` or outside the repository. The private settings files, the default correction registry and generated outputs are ignored; the generic starters are shared.

Each stage opens with instructions for running it in RStudio. In `00b_` through `05b_`, choose **Knit** for a fresh R session and a saved HTML report, or **Run All** to work with the results in your current session. Both execute the stage. Use the green arrow on an individual chunk when the instructions call for a review or decision. You can reopen saved HTML at any time to read it. Use **Code → Show All Code** to reveal the folded code. [RStudio guide to running code](https://docs.posit.co/ide/user/ide/guide/code/execution.html#computational-documents)

For existing projects, see [adding downloads](docs/precleaned_data.md#later-downloads) and [what to rerun after changes](docs/precleaned_data.md#reruns).

## R package environment

On first use or after `renv.lock` changes, run these in the project's RStudio Console. Startup activates the project library through renv.

```r
renv::restore()
renv::status()
```

Review reported differences, then restart R. Restore dependencies separately in each checkout. When changing dependencies, review [which source files renv scans](docs/project_setup.md#dependency-discovery) and the resulting lockfile.

RStudio supplies Pandoc for HTML reports. Windows source builds may need Rtools45. The optional weather views in `01c_`, `03b_` and `03c_` share the Python FLUXNET interval reader with the `05b_` environmental merge through reticulate. For interactive RStudio plots, select **AGG** under **Tools > Global Options > General > Graphics > Backend**.

## Shared stages

| Notebook | Purpose |
|---|---|
| [01a Resolve downloads](01a_resolve_same_date_duplicates.Rmd) | Review sensor identity and select downloads |
| [01b Merge histories](01b_merge_full_series.Rmd) | Reconcile readings and assign deployments |
| [01c QA/QC and preclean](01c_qaqc_precleaning.Rmd) | Review site-wide signals, flags and gaps and save the full histories of all reviewed series |
| [02a Edit data selection](templates/02a_edit_data_selection.Rmd) | Save the series, dates and formats in your private copy |
| [02b Format package inputs](02b_format_package_inputs.Rmd) | Export independent inputs for the selected packages |
| [02c Edit package settings](templates/02c_edit_package_settings.Rmd) | Save processing and review choices before running the package notebooks |

Stages create their output folders automatically. See [generated folders and contents](docs/output_folders.md).

## Choose what to run next

After the site-wide `01c_` review, save your series, dates and package formats in the private `02a_edit_data_selection.Rmd`. Use one explicit period across the three routes for comparison. It can span consecutive growing seasons and the intervening winter. The [03a reviewed history](03a_treenetproc.Rmd#read-the-reviewed-history-across-years) shows what happens at the year boundary, and `04b_` includes a shorter stem-cycle view. Save package processing and review choices in `02c_edit_package_settings.Rmd`, comparison figure choices in `04a_edit_comparison_settings.Rmd` and merge choices in `05a_edit_merge_settings.Rmd`. By default, `03b_` leaves gaps unfilled and `03c_` attempts to fill them before detecting stem cycles.

| Route | Notebook and result |
|---|---|
| treenetproc | [03a](03a_treenetproc.Rmd): alignment, cleaning/review, manual corrections and export |
| dendRoAnalyst | [03b](03b_dendRoAnalyst.Rmd) saves native zero-growth and stem-cycle results with optional [phase weather summaries](03b_dendRoAnalyst.Rmd#phase-weather) |
| dendrometeR | [03c](03c_dendrometeR.Rmd) saves native stem-cycle results with an optional [half-hour precipitation view](03c_dendrometeR.Rmd#precipitation-context) |
| Final method comparisons | Review [04a comparison settings](templates/04a_edit_comparison_settings.Rmd), then run [04b Compare growth](04b_compare_growth.Rmd) on the saved `03_` results |
| Environmental merge | Review [05a merge settings](templates/05a_edit_merge_settings.Rmd), then run [05b Merge environmental data](05b_merge_environmental_data.Rmd) to join reviewed `03a_` exports to FLUXNET |

Each package notebook ends with an optional section that Knit skips. Choose [treenetproc season estimates and figures](03a_treenetproc.Rmd#optional-analyses), [dendRoAnalyst phase weather](03b_dendRoAnalyst.Rmd#optional-analyses), or [dendrometeR precipitation context](03c_dendrometeR.Rmd#optional-analyses). Each section also includes package demonstrations.

`renv::restore()` installs the tested versions of all three packages from the lockfile (treenetproc 0.1.4, dendRoAnalyst 2.0.0 and dendrometeR 1.1.1).

treenetproc processing follows instrument cadence by default. The merge separately selects existing points using `merge_reso`, without averaging or changing the full-resolution export. See [merge settings](05b_merge_environmental_data.Rmd#inputs-and-alignment).

## Reference

[Setup and maintenance](docs/project_setup.md) · [Workflow diagrams and report appendices](docs/workflow.md) · [Generated folders and contents](docs/output_folders.md) · [Deployments and reconciliation](docs/deployment_metadata.md) · [Checkpoint and export formats](docs/precleaned_data.md) · [Native growth outputs](docs/growth_comparison.md) · [Preprocessing comparison plan](docs/preprocessing_comparison.md)

## License and reuse

Original code, notebooks and documentation: [GPL-3.0-or-later](LICENSE). Copyright (c) 2026 Emma Williams and Mike Williams, for their respective contributions. Bundled fonts use the [SIL OFL](fonts/OFL.txt); the renv bootstrap uses [MIT](renv/LICENSE). External packages and data retain their own terms.

## Citation

Cite the repository version or commit and the packages and datasets used. [Authors and citation metadata](CITATION.cff)
