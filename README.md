# pd2env

pd2env is a configurable workflow for quality control and processing of TOMST point-dendrometer data and integration with co-located environmental observations.

It is designed to support reproducible processing. The main processing and environmental-integration route ends with a time-aligned dendrometer and environmental dataset. Independent package routes, method comparisons, and optional demonstrations are also included. Full integration and scientific validation are pending.

## Start here

The project disables workspace restoration and saving to avoid reusing objects from earlier runs. Start each full run in a fresh R session.

1. Open `pd2env.Rproj` in RStudio with R 4.5.2. Project startup creates `00a_edit_settings.Rmd` from the [public starter](templates/00a_edit_settings.Rmd) if it is missing and preserves an existing file. Follow the [package environment instructions](#r-package-environment).
2. Edit the private `00a_edit_settings.Rmd` using the explanations beside each setting, save it, then run [00b Load and Check Settings](00b_load_and_check_settings.Rmd) to load and check your choices. You do not need to knit `00a_`.
3. Keep original TOMST `data_` files and supporting download documents, including available command/binary records and download logs, under the same overall folder selected by `raw_dendro_dir`. They may be in separate subfolders; all subfolders are searched automatically. Fill a private copy of the [deployment CSV template](templates/deployment_metadata.csv).
4. Run the stages below in order and review each stage's reports. Stop after `02_` if you only need package inputs.

To work through a stage in RStudio, open its `.Rmd` and run the chunks from the top. Choose **Knit to HTML** to run the stage and save a preview beside the notebook. Knitting writes the stage’s usual outputs. Reopen the saved HTML to review it without processing again. In stages `00b_` through `05_`, code starts folded and results stay visible. Use **Code → Show All Code** in the preview, or change `code_folding: hide` to `code_folding: show` at the top of one `.Rmd` to change its default.

Keep private inputs under ignored `data/` or outside the repository. The default output folders and correction registry are ignored. `00a_edit_settings.Rmd` keeps site-specific paths and choices outside normal code commits, so workflow updates can preserve your configuration and the same code can serve other sites.

For new downloads in an existing project, follow the [later-download procedure](docs/precleaned_data.md#later-downloads).

`00a_` groups editable settings by workflow stage and keeps shared settings such as the site clock together. The project-root `00a_` is ignored by Git. The generic starter under `templates/` is shared. Each stage shows its loaded settings. For example, `01c_` shows which error flags it will keep. `00b_` loads the starter defaults, reads your saved choices, validates the effective settings and loads deployments. Your local settings and ignored data stay in the working folder when you switch branches. Commit reusable code fixes on a testing branch and merge them back into `main`; keep the local file and data out of those commits. After changing settings, rerun `00b_` and the affected stages.

## R package environment

On first use or after pulling a changed `renv.lock`, allow renv to bootstrap when the project opens. `.Rprofile` activates the project library. Run these commands in the project's RStudio Console:

```r
# Restore recorded package versions, then report environment differences.
renv::restore()
renv::status()
```

Inspect reported differences, then restart R before processing. New measurements use the same package environment; change package versions deliberately and review the lockfile changes. Use the lockfile to restore dependencies in each checkout. Clean-environment restoration and full workflow validation remain pending.

R and RStudio are installed separately. HTML reports need Pandoc; RStudio includes it, and `rmarkdown::pandoc_available()` checks availability. On Windows, Rtools45 may be needed to compile packages from source for R 4.5.x. Stage `05_` runs Python through reticulate; its script uses Python's standard library. External tools need their own setup alongside the restored R packages.

[`.renvignore`](.renvignore) tells renv which files to examine for package requirements, using filename and location rules. It includes public root-level R Markdown notebooks whose names start with two digits, `helpers_*.R` files in the project root, `.Rprofile`, and the settings starter under `templates/`. The private project-root `00a_edit_settings.Rmd` is explicitly excluded.

It does not recognize personal scripts. For example, `scratch_plots.R` is excluded because its name does not match, while `helpers_experiment.R` would still be included.

Files outside those patterns do not contribute package requirements when you run `renv::snapshot()`. Keep those naming patterns reserved for workflow code, extend the allowlist when needed, and review the generated lockfile changes before committing.

Figures in `01c_` and `03a_` use bundled Lato fonts through `systemfonts` and `ragg`. Notebook figures use the `ragg_png` device; `ggsave()` selects ragg for PNGs when it is installed. For interactive plots in RStudio, select **AGG** under **Tools > Global Options > General > Graphics > Backend**. [Font rendering](https://systemfonts.r-lib.org/articles/systemfonts.html)

## Shared stages

| Notebook | What to review | Main outputs |
|---|---|---|
| [01a Resolve downloads](01a_resolve_same_date_duplicates.Rmd) | Content-based identity, same-date redundancy, and review in R | `01a_same_date_resolved/`, `01a_resolution_reports/` |
| [01b Merge histories](01b_merge_full_series.Rmd) | Deployment assignments and raw coverage | `01b_full_series/`, `01b_merge_reports/` |
| [01c QA/QC and preclean](01c_qaqc_precleaning.Rmd) | Signal, flags, gaps, and reviewed exclusions | `01c_precleaned/`, `01c_eda_plots_reports/` |
| [02 Format package inputs](02_format_package_inputs.Rmd) | Selected formats, units, and retained coverage | `02_package_inputs/` |

The stages create these output folders as needed. The [generated-folder inventory](docs/output_folders.md) lists which stage creates each folder and what goes into it, including optional package routes, review files, figures and caches. For detailed file contracts, see [download and reconciliation reports](docs/deployment_metadata.md), [checkpoint contents](docs/precleaned_data.md#checkpoint) and [package-input files](docs/precleaned_data.md#package-formatting). Output folders use fixed project paths defined in `00b_` or their stage notebooks; `00a_` retains editable input-file locations and processing choices.

## Choose what to run next

`01a_` checks every nonempty export before comparing copies and shorter records. It writes a Markdown explanation and detailed CSV tables; approvals stay in R and are saved automatically. Open output decisions keep `01b_` blocked while clear selections are copied unchanged. No flags or repeated readings are removed. Missing confirmation alone does not require review. An unconfirmed file is checked for ordered containment against positively confirmed same-sensor exports from other dates; its identity basis stays explicit.

- **03a treenetproc.** Run [03a Process and review](03a_treenetproc.Rmd), working through its alignment, cleaning and review, manual corrections, and export sections in order. Select a tree and year in `00a_edit_settings.Rmd` for detail plots.
- **03b dendRoAnalyst or 03c dendrometeR.** Choose [03b dendRoAnalyst](03b_dendRoAnalyst.Rmd) or [03c dendrometeR](03c_dendrometeR.Rmd). Results go to the corresponding `03_<package>_output/` folder.
- **Method comparisons.** Export all three formats in `02_` and run [04 Compare zero-growth and stem-cycle outputs](04_compare_growth.Rmd). Zero-growth pairs treenetproc with dendRoAnalyst; stem-cycle pairs dendrometeR with dendRoAnalyst. Each comparison uses separate rows for native units and baselines.
- **FLUXNET merge.** Run [05 Merge environmental data](05_merge_environmental_data.Rmd) after the export section of `03a_`. Other package integrations are planned.

Each `03_` notebook follows its package's preparation, native processing, review and export capabilities. Additional demonstrations follow the current route: [treenetproc phases and L1 correction](03a_treenetproc.Rmd#package-demonstrations), [dendRoAnalyst daily, growth, water-deficit and climate methods](03b_dendRoAnalyst.Rmd#package-demonstrations), and [dendrometeR daily statistics, native plots and climate segmentation](03c_dendrometeR.Rmd#package-demonstrations). These chunks have `eval=FALSE` and are run manually. They prefer saved project results, use labeled bundled paired examples where site climate inputs are not prepared, and do not supply the `05_` merge. Their syntax and API use have been reviewed; execution and scientific validation remain pending.

Set `package_outputs`, `process_series`, and `process_period` before `02_`. Series and date selection limits saved inputs before widening or gridding. `NULL` keeps all series or dates for export. The standalone dendRoAnalyst and dendrometeR stages and the `04_` comparison require an explicit `process_period`. The reviewed treenetproc route can use the full exported record. Rerun `02_` onward after changing the selection. Review gaps and seasonal assumptions before enabling filling. Comparison figures keep every selected series visible, with workflow blocks, native errors and warnings recorded in `processing_status.csv`.

Tested versions are treenetproc 0.1.4, dendRoAnalyst 2.0.0, and dendrometeR 1.1.1. The latter two are not yet recorded in `renv.lock`; install them in a freshly restored project library when using their routes:

```r
renv::install(c("dendRoAnalyst@2.0.0", "dendrometeR@1.1.1"), lock = FALSE)
```

treenetproc processing uses `reso`, which defaults to the configured instrument interval (15 minutes in the starter). Its saved outputs retain that processing grid. In `05_`, `merge_reso` separately selects existing dendrometer boundary points: `30` keeps `:00` and `:30`; `60` keeps only `:00`. Values are copied unchanged without averaging, interpolation or timestamp shifts, and the full-resolution export is preserved. FLUXNET keeps its half-hourly rows.

The environmental merge uses Python's standard library. Set `fluxnet_columns` and `merge_period` in `00a_edit_settings.Rmd` to limit environmental columns and join dates before loading the merge tables. `NULL` keeps all source columns or dates. Both interval boundaries are retained. Changing these settings or `merge_reso` requires rerunning only `05_`; changing `reso` requires rerunning treenetproc processing. [Selection and outputs](05_merge_environmental_data.Rmd#select-columns-and-dates)

## Reference

[Workflow diagram](docs/workflow.md) · [Generated folders and contents](docs/output_folders.md) · [Deployments and reconciliation](docs/deployment_metadata.md) · [Checkpoint and export formats](docs/precleaned_data.md) · [Native growth outputs](docs/growth_comparison.md) · [Preprocessing comparison plan](docs/preprocessing_comparison.md)

## License and reuse

Original project code, notebooks, and documentation are licensed under [GPL-3.0-or-later](LICENSE). Copyright (c) 2026 Emma Williams and Mike Williams, for their respective contributions.

Academic and commercial use, modification, and redistribution are permitted under the license. When distributing modified versions, provide corresponding source under GPL terms and preserve the required notices. Internal modifications do not have to be published. The software is provided without warranty. [Full license](LICENSE)

The bundled fonts and bootstrap retain their original licenses. External packages and data have their own terms. [Lato OFL](fonts/OFL.txt) · [renv MIT license](renv/LICENSE)

## Citation

Cite the repository version or commit used, along with the packages and datasets used in the work. [Citation metadata](CITATION.cff)

**Authors:** Emma Williams ([ORCID](https://orcid.org/0009-0004-1757-8869)) and [Mike Williams](https://mikebwilliams.com).
