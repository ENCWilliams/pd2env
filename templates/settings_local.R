# Copy to settings_local.R in the project root; that local copy is ignored by Git.
# Fill in your site values and existing input locations before running the workflow.
site_id <- NULL
project_tz <- "UTC"
raw_dendro_dir <- NULL
fluxnet_input_file <- NULL
deployment_metadata_file <- NULL

# Add other settings from 00_project_setup.Rmd only when you want to override their defaults.
# For inputs under the ignored data folder, build paths with here::here("data", ...).
