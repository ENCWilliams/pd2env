# Prefer an existing private settings file when creating one under a new name.
local({
  previous_names <- list(
    "00a_edit_site_settings.Rmd" = "00a_edit_settings.Rmd",
    "02a_edit_data_selection.Rmd" = c("02a_edit_settings.Rmd", "02_edit_settings.Rmd"),
    "02c_edit_package_settings.Rmd" = "03_edit_settings.Rmd",
    "05a_edit_merge_settings.Rmd" = "05_edit_settings.Rmd"
  )
  for (settings_file in names(previous_names)) {
    if (file.exists(settings_file)) next
    candidates <- c(previous_names[[settings_file]], file.path("templates", settings_file))
    settings_source <- candidates[file.exists(candidates)][1L]
    if (is.na(settings_source)) next
    copy_source <- settings_source
    if (identical(settings_source, file.path("templates", "00a_edit_site_settings.Rmd"))) {
      # Adjust starter links for the private notebook one folder higher.
      starter <- readLines(settings_source, encoding = "UTF-8")
      starter <- gsub("](../guides/", "](guides/", starter, fixed = TRUE)
      starter <- gsub("](../templates/", "](templates/", starter, fixed = TRUE)
      copy_source <- tempfile(fileext = ".Rmd")
      writeLines(enc2utf8(starter), copy_source, useBytes = TRUE)
    }
    created <- file.copy(copy_source, settings_file, overwrite = FALSE)
    if (copy_source != settings_source) unlink(copy_source)
    if (created) {
      message("Created ", settings_file, " from ", settings_source, ". Review and save its settings before use.")
    }
  }
})

# Activate the project-specific package library recorded in renv.lock.
source("renv/activate.R")
