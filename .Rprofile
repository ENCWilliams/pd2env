# Prepare missing private settings from the public starters.
for (settings_file in c("00a_edit_settings.Rmd", "02_edit_settings.Rmd",
                       "03_edit_settings.Rmd", "04_edit_settings.Rmd", "05_edit_settings.Rmd")) {
  if (!file.exists(settings_file)) {
    file.copy(file.path("templates", settings_file), settings_file, overwrite = FALSE)
    message("Created ", settings_file, "; edit and save it before running the stages that use it.")
  }
}

# Activate the project-specific package library recorded in renv.lock.
source("renv/activate.R")
