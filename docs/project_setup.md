# Project setup and maintenance

Follow the [README startup instructions](../README.md#start-here) for a first run. This guide keeps the additional setup and maintenance details.

## Settings and R sessions

The project disables workspace restoration and saving to avoid reusing objects from earlier runs. Start each full run in a fresh R session.

Use `00a_` for site inputs and shared settings, including the private correction CSV path. The project-root `00a_` is ignored by Git. The generic starter under `templates/` is shared. Each stage shows its loaded settings. For example, `01b_` shows which error flags it will keep before reconciling the downloads. `00b_` loads the starter defaults, reads your saved choices, validates the effective settings and loads deployments. After changing settings in `00a_`, rerun `00b_` and the affected stages. See [what to rerun](precleaned_data.md#reruns).

`00a_edit_settings.Rmd` keeps site-specific paths and choices outside normal code commits, so workflow updates can preserve your configuration and the same code can serve other sites. Startup creates a missing private copy and preserves an existing file. Keep private inputs under ignored `data/` or outside the repository; default output folders and the correction registry are also ignored.

If you used custom values in an older private `00a_`, carry them into the editable chunks in their new locations before running those stages. Choose package formats in `02_`. Set treenetproc cleaning and season thresholds near the top of `03a_` and choose diagnostics beside its plots. Choose the stem-cycle close-up in `04_` and merge spacing, columns and dates in `05_`. If your older `00a_` enabled `fill_package_gaps`, review the separate gap-filling settings at the top of `03b_` and `03c_`. Both start at `FALSE`. Each stage uses the values in its own chunks for those choices.

## Package environment

Follow the [package restoration instructions](../README.md#r-package-environment). On first use or after pulling a changed `renv.lock`, allow renv to bootstrap when the project opens. `.Rprofile` activates the project library. Inspect reported differences, then restart R before processing.

New measurements use the same package environment; change package versions deliberately and review the lockfile changes. Use the lockfile to restore dependencies in each checkout. Clean-environment restoration and full workflow validation remain pending. The optional dendRoAnalyst and dendrometeR routes need the separate installations listed in the README.

### Dependency discovery

[`.renvignore`](../.renvignore) tells renv which files to examine for package requirements, using filename and location rules. It includes public root-level R Markdown notebooks whose names start with two digits, `helpers_*.R` files in the project root, `.Rprofile`, and the settings starter under `templates/`. The private project-root `00a_edit_settings.Rmd` is explicitly excluded.

It does not recognize personal scripts. For example, `scratch_plots.R` is excluded because its name does not match, while `helpers_experiment.R` would still be included.

Files outside those patterns do not contribute package requirements when you run `renv::snapshot()`. Keep those naming patterns reserved for workflow code, extend the allowlist when needed, and review the generated lockfile changes before committing.

### External tools

R and RStudio are installed separately. RStudio includes Pandoc for HTML reports, and `rmarkdown::pandoc_available()` checks availability. On Windows, Rtools45 may be needed to compile packages from source for R 4.5.x. The optional `01c_` weather view and `05_` environmental merge use Python through reticulate. Their shared FLUXNET reader uses Python's standard library.

### Fonts and graphics

The shared figure theme in `01c_` and `03a_` uses the graphics device’s standard sans-serif font. Notebook figures use the `ragg_png` device, and `ggsave()` uses ragg for PNGs when installed. For interactive plots in RStudio, select **AGG** under **Tools > Global Options > General > Graphics > Backend**.

## Notebook previews

To work through a stage in RStudio, open its `.Rmd` and run the chunks from the top. Choose **Knit to HTML** to run the stage and save a preview beside the notebook. Knitting writes the stage's usual outputs. Reopen the saved HTML to review it without processing again. In stages `00b_` through `05_`, code starts folded and results stay visible. Use **Code → Show All Code** in the preview, or change `code_folding: hide` to `code_folding: show` at the top of one `.Rmd` to change its default.

## Reusable code changes

Your local settings and ignored data stay in the working folder when you switch branches. Commit reusable code fixes on a testing branch and merge them back into `main`; keep the local file and data out of those commits.

## License and reuse

Academic and commercial use, modification, and redistribution are permitted under the [GPL-3.0-or-later license](../LICENSE). When distributing modified versions, provide corresponding source under GPL terms and preserve the required notices. Internal modifications do not have to be published. The software is provided without warranty.

The bundled fonts and bootstrap retain their original licenses. External packages and data have their own terms. [Lato OFL](../fonts/OFL.txt) · [renv MIT license](../renv/LICENSE) · [Authors and citation metadata](../CITATION.cff)
