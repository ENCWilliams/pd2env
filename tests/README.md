# Development checks

Use these scripts to check individual parts of pd2env after a code change. The numbered workflow runs independently of them. Start in the project root when running a check so the script can find its helpers and notebooks.

## Settings and deployments

- [test_helper_setup.R](test_helper_setup.R) checks settings loading and report filenames. Its setup check still expects a UTC default, while the current starter requires the user to enter the site offset.
- [test_deployment_site_config.R](test_deployment_site_config.R) checks CSV column mapping, usable dates, and assignment of readings when a sensor moves or is replaced.
- [test_deployment_series_ids.R](test_deployment_series_ids.R) checks how tree and organ labels become series IDs and filenames, including labels that produce the same ID.

## Raw downloads and quality control

- [test_raw_file_screening.R](test_raw_file_screening.R) checks sensor identity evidence, file selection, and when a changed input invalidates an earlier review decision.
- [test_same_date_ties.R](test_same_date_ties.R) checks whether the tie helper recognizes identical readings with different row indices and flags differing readings for review.
- [test_structural_qc.R](test_structural_qc.R) checks integer fields such as time-zone codes and error flags, and that `01c_` reads only series files listed in the manifest.
- [test_raw_completeness.R](test_raw_completeness.R) checks expected and missing readings within deployment dates, including full missing days, repeated timestamps, and off-grid readings.
- [test_raw_missingness_plot.R](test_raw_missingness_plot.R) checks the `01b_` plot of daily gaps, including how it distinguishes a day with no readings from a day outside the deployment.

## Package inputs and growth comparisons

- [test_precleaning_formats.R](test_precleaning_formats.R) checks how reviewed readings become inputs for each package, including units, time grids, and detection of stale inputs.
- [test_growth_comparison.R](test_growth_comparison.R) compares zero-growth and stem-cycle values against native package results. It references an earlier version of `04_`, including the former `native-commands` chunk.

## Time alignment and the environmental merge

- [test_time_alignment.R](test_time_alignment.R) checks fixed UTC offsets, local timestamps across midnight, and the spacing of dendrometer readings.
- [test_time_alignment.py](test_time_alignment.py) checks how the merge aligns dendrometer readings with FLUXNET intervals using either interval boundary, retains tower half-hours at hourly dendrometer spacing, and preserves completed outputs when an input is invalid.
