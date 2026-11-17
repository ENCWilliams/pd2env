# Prepare private settings before the user reaches the numbered stages.
if (!file.exists("00a_project_settings.Rmd")) {
  file.copy("templates/00a_project_settings.Rmd", "00a_project_settings.Rmd",
            overwrite = FALSE)
  message("Created 00a_project_settings.Rmd; edit it before running 00b_project_setup.Rmd.")
}

# Activate the project-specific package library recorded in renv.lock.
source("renv/activate.R")
