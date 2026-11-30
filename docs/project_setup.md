# Project setup and maintenance

Follow the [README startup instructions](../README.md#start-here) for a first run. This guide keeps the additional setup and maintenance details.

## Settings and R sessions

The project disables workspace restoration and saving to avoid reusing objects from earlier runs. Start each full run in a fresh R session.

Use the private `00a_edit_site_settings.Rmd` for site inputs and shared settings, including the correction CSV path. Use the private `02a_edit_data_selection.Rmd` for study series, dates and package formats. Use `02c_edit_package_settings.Rmd` for package processing and review, `04a_edit_comparison_settings.Rmd` for comparison figures, and `05a_edit_merge_settings.Rmd` for the environmental merge. All five are ignored by Git and have generic starters under `templates/`. Each stage shows its loaded settings. For example, `01b_` shows which error flags it will keep before reconciling the downloads. `00b_` loads the starter defaults, reads your saved choices, validates the effective settings and loads deployments. After changing settings in `00a_`, rerun `00b_` and the affected stages. See [what to rerun](precleaned_data.md#reruns).

The private settings files keep site paths and study choices outside normal code commits. Startup creates missing files and preserves existing copies. Editing and saving is sufficient. `00b_` loads the site settings. After `01c_` saves all reviewed series, `02b_` reads the selections from `02a_` and records them in `02_package_inputs/input_settings.csv`. The package, comparison and merge stages load their own settings where needed. Keep private inputs under ignored `data/` or outside the repository. The default output folders and correction registry are also ignored.

If you used custom values in an older private `00a_`, carry them into the relevant private settings files before running those stages. Save study series, dates and package formats in `02a_edit_data_selection.Rmd`. Set package processing and review choices in `02c_edit_package_settings.Rmd`, the comparison close-up in `04a_edit_comparison_settings.Rmd`, and merge spacing, columns and dates in `05a_edit_merge_settings.Rmd`. If your older `00a_` enabled `fill_package_gaps`, review the separate gap-filling settings in `02c_edit_package_settings.Rmd`. `03b_` starts with filling off and `03c_` starts with filling on. Each stage reloads and displays its relevant private settings.

For the treenetproc processing interval, an older private `00a_` value still applies if the private `02c_` has no `reso` entry. Move a custom interval to `02c_` to keep it, or set `reso <- NULL` there to follow the instrument’s recording interval.

If a newly named private file is missing, startup copies the matching older private file when available. This preserves site settings from `00a_edit_settings.Rmd`, study choices from `02a_edit_settings.Rmd` or `02_edit_settings.Rmd`, package options from `03_edit_settings.Rmd`, comparison settings from `04_edit_settings.Rmd` and merge settings from `05_edit_settings.Rmd`. Edit the files under their new names after startup.

## Package environment

Follow the [package restoration instructions](../README.md#r-package-environment). On first use or after pulling a changed `renv.lock`, allow renv to bootstrap when the project opens. `.Rprofile` activates the project library. Inspect reported differences, then restart R before processing.

New measurements use the same package environment. Run `renv::restore()` in each checkout to install dependencies for all three routes. When changing package versions, review the lockfile changes. Clean-environment restoration and full workflow validation remain pending.

### Dependency discovery

[`.renvignore`](../.renvignore) tells renv which files to examine for package requirements. Its rules include the public stage notebooks from `00b_` through `05b_`, root-level `helpers_*.R` files, `.Rprofile`, and the settings starters under `templates/`. The project-root private settings files are excluded.

It does not recognize personal scripts. For example, `scratch_plots.R` is excluded because its name does not match, while `helpers_experiment.R` would still be included.

Files outside those patterns do not contribute package requirements when you run `renv::snapshot()`. Keep those naming patterns reserved for workflow code, extend the allowlist when needed, and review the generated lockfile changes before committing.

### External tools

R and RStudio are installed separately. RStudio includes Pandoc for HTML reports, and `rmarkdown::pandoc_available()` checks availability. On Windows, Rtools45 may be needed to compile packages from source for R 4.5.x. The optional `01c_` weather view and `05b_` environmental merge use Python through reticulate. Their shared FLUXNET reader uses Python's standard library.

### Fonts and graphics

The shared figure theme in `01c_` and `03a_` uses the graphics device’s standard sans-serif font. Notebook figures use the `ragg_png` device, and `ggsave()` uses ragg for PNGs when installed. For interactive plots in RStudio, select **AGG** under **Tools > Global Options > General > Graphics > Backend**.

## Notebook previews

To work through a stage in RStudio, open its `.Rmd` and run the chunks from the top. Choose **Knit to HTML** to run the stage and save a preview beside the notebook. Knitting writes the stage's usual outputs. Reopen the saved HTML to review it without processing again. In stages `00b_` through `05b_`, code starts folded and results stay visible. Use **Code → Show All Code** in the preview, or change `code_folding: hide` to `code_folding: show` at the top of one `.Rmd` to change its default.

## Reusable code changes

Your local settings and ignored data stay in the working folder when you switch branches. Commit reusable code fixes on a testing branch and merge them back into `main`; keep the local file and data out of those commits.

## License and reuse

Academic and commercial use, modification, and redistribution are permitted under the [GPL-3.0-or-later license](../LICENSE). When distributing modified versions, provide corresponding source under GPL terms and preserve the required notices. Internal modifications do not have to be published. The software is provided without warranty.

The bundled fonts and bootstrap retain their original licenses. External packages and data have their own terms. [Lato OFL](../fonts/OFL.txt) · [renv MIT license](../renv/LICENSE) · [Authors and citation metadata](../CITATION.cff)
