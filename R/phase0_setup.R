# Create the project folders
dir.create("R", showWarnings = FALSE)
dir.create("data", showWarnings = FALSE)
dir.create("outputs", showWarnings = FALSE)
dir.create("figures", showWarnings = FALSE)

# Create a basic README file
if (!file.exists("README.md")) {
  file.create("README.md")
}

# Install packages needed for the next phase
install.packages(c(
  "readr",
  "dplyr",
  "lubridate",
  "ggplot2"
))

# Confirm the project location and contents
getwd()
list.files()

#confirm input data
list.files("data")
