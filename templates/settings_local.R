# Setup copies this starter to a missing settings_local.R; that local copy is ignored by Git.

# Required site settings: fill in the values needed by the stages you will run.
site_id <- NULL  # Required for deployment metadata and 05_.
raw_dendro_dir <- NULL  # Required for 01a_.
deployment_metadata_file <- NULL  # Required for 01b_.
fluxnet_input_file <- NULL  # Required only for the environmental merge in 05_.

# Optional Settings with Defaults: change UTC if your site's fixed standard-time zone differs.
project_tz <- "UTC"

# Add other settings from 00_project_setup.Rmd only when you want to override their defaults.
# Set process_period explicitly before standalone package processing or 04_ comparisons.
# For inputs under the ignored data folder, build paths with here::here("data", ...).
