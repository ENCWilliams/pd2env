# Site templates

Open `pd2env.Rproj` to create any missing private settings notebooks in the main project folder. Edit and save those copies there. The two CSV starters are handled separately.

| Starter | When and where to use it |
|---|---|
| [00a_edit_site_settings.Rmd](00a_edit_site_settings.Rmd) | Before setup, enter the site ID, fixed UTC offset, and input paths, and confirm the instrument’s recording interval. |
| [deployment_metadata.csv](deployment_metadata.csv) | Save a private copy, such as `data/deployments.csv`. Add one row per deployment and set `deployment_metadata_file` in `00a_` to its path. |
| [02a_edit_data_selection.Rmd](02a_edit_data_selection.Rmd) | After reviewing the site in `01c_`, choose the series, dates, and package formats to export with `02b_`. |
| [02c_edit_package_settings.Rmd](02c_edit_package_settings.Rmd) | Before running a `03_` package notebook, review its processing and plot settings. |
| [dendro_corrections.csv](dendro_corrections.csv) | The manual correction section of `03a_` creates a private CSV at `corrections_csv` if one is missing. Record each approved correction and its reason in that copy. |
| [05a_edit_merge_settings.Rmd](05a_edit_merge_settings.Rmd) | For the optional `05b_` environmental merge, choose the dendrometer point spacing, tower columns, and date range. |

For a worked example of a sensor move and replacement, see the [deployment metadata guide](../guides/deployment_metadata.md).
