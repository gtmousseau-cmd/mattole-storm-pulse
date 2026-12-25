library(readr)
library(dplyr)
library(lubridate)

event_precip <- read_csv(
  "data/event.csv",
  show_col_types = FALSE
)

event_discharge <- read_csv(
  "data/event_discharge.csv",
  show_col_types = FALSE
)

names(event_precip)
glimpse(event_precip)

names(event_discharge)
glimpse(event_discharge)

# Precipitation checks
event_precip |>
  summarise(
    first_time = min(datetime),
    last_time = max(datetime),
    records = n(),
    stations = n_distinct(station),
    missing_time = sum(is.na(datetime)),
    missing_precip = sum(is.na(precip_in)),
    total_precip_in = sum(precip_in, na.rm = TRUE),
    units = paste(unique(data_status), collapse = ", ")
  )

# Discharge checks
event_discharge |>
  summarise(
    first_time = min(time),
    last_time = max(time),
    records = n(),
    missing_time = sum(is.na(time)),
    missing_discharge = sum(is.na(value)),
    discharge_units = paste(
      unique(unit_of_measure),
      collapse = ", "
    )
  )

# Confirm precipitation time steps
event_precip |>
  arrange(datetime) |>
  summarise(
    minimum_step_hours = min(
      as.numeric(difftime(datetime, lag(datetime), units = "hours")),
      na.rm = TRUE
    ),
    median_step_hours = median(
      as.numeric(difftime(datetime, lag(datetime), units = "hours")),
      na.rm = TRUE
    ),
    maximum_step_hours = max(
      as.numeric(difftime(datetime, lag(datetime), units = "hours")),
      na.rm = TRUE
    )
  )

# Confirm discharge time steps
event_discharge |>
  arrange(time) |>
  summarise(
    minimum_step_minutes = min(
      as.numeric(difftime(time, lag(time), units = "mins")),
      na.rm = TRUE
    ),
    median_step_minutes = median(
      as.numeric(difftime(time, lag(time), units = "mins")),
      na.rm = TRUE
    ),
    maximum_step_minutes = max(
      as.numeric(difftime(time, lag(time), units = "mins")),
      na.rm = TRUE
    )
  )

#---------------------------------------------------------------------
## Next code block!
event_precip |>
  summarise(
    total_precip_in = sum(precip_in, na.rm = TRUE),
    precipitation_status = paste(
      unique(data_status),
      collapse = ", "
    )
  )

event_discharge |>
  count(unit_of_measure)

#-----------------------------------------------------------------
## next code block
# Load the full discharge record so boundary hours are complete
discharge_raw <- read_csv(
  "data/discharge.csv",
  show_col_types = FALSE
)

# Convert precipitation from inches to millimeters
event_precip_hourly <- event_precip |>
  transmute(
    time = datetime,
    precip_mm = precip_in * 25.4
  )

# Define the selected event window
event_start <- min(event_precip_hourly$time)
event_end <- max(event_precip_hourly$time)

# Include the complete final hour of discharge observations
discharge_for_event <- discharge_raw |>
  filter(
    time >= event_start,
    time < event_end + hours(1)
  )

# Aggregate four 15-minute discharge values into each hourly mean
event_discharge_hourly <- discharge_for_event |>
  mutate(hour = floor_date(time, unit = "hour")) |>
  group_by(hour) |>
  summarise(
    n_15min = n(),
    discharge_m3s =
      mean(value, na.rm = TRUE) * 0.028316846592,
    .groups = "drop"
  ) |>
  rename(time = hour)

# Confirm every hourly mean uses four 15-minute observations
event_discharge_hourly |>
  count(n_15min)

# Create the clean hourly event table
event_clean <- event_precip_hourly |>
  left_join(event_discharge_hourly, by = "time") |>
  mutate(event_id = 110) |>
  select(event_id, time, precip_mm, discharge_m3s, n_15min)

# Check for missing hourly discharge values
event_clean |>
  summarise(
    records = n(),
    first_time = min(time),
    last_time = max(time),
    missing_precip = sum(is.na(precip_mm)),
    missing_discharge = sum(is.na(discharge_m3s)),
    minimum_n_15min = min(n_15min),
    maximum_n_15min = max(n_15min)
  )

# Save the clean hourly event table
write_csv(
  event_clean,
  "data/event_clean.csv"
)

# -------------------------------------------------------------------
## NEXT CODE BLOCK
library(ggplot2)

file.exists("data/event_clean.csv")

glimpse(event_clean)

event_clean |>
  summarise(
    total_precip_mm = sum(precip_mm, na.rm = TRUE),
    maximum_precip_mm = max(precip_mm, na.rm = TRUE),
    maximum_precip_time = time[which.max(precip_mm)],
    peak_hourly_discharge_m3s = max(discharge_m3s, na.rm = TRUE),
    peak_hourly_discharge_time = time[which.max(discharge_m3s)]
  )

ggplot(event_clean, aes(x = time, y = discharge_m3s)) +
  geom_line() +
  labs(
    title = "Event 110 Hourly Mean Discharge",
    x = "Time (UTC)",
    y = "Discharge (m³/s)"
  )

ggplot(event_clean, aes(x = time, y = precip_mm)) +
  geom_col() +
  labs(
    title = "Event 110 Hourly Precipitation",
    x = "Time (UTC)",
    y = "Precipitation (mm)"
  )

#-----------------------------------------------------------
## next code block
ggplot(event_clean, aes(x = time, y = discharge_m3s)) +
  geom_line() +
  labs(
    title = "Event 110 Hourly Mean Discharge",
    x = "Time (UTC)",
    y = "Discharge (m³/s)"
  )

#-------------------------------------------------------
## Next code block
#-----------------------------------------------------------
## Final Phase 2 checkpoint

# Reload the saved clean event table
event <- read_csv(
  "data/event_clean.csv",
  show_col_types = FALSE
)

names(event)
glimpse(event)

event |>
  summarise(
    records = n(),
    first_time = min(time),
    last_time = max(time),
    missing_precip = sum(is.na(precip_mm)),
    missing_discharge = sum(is.na(discharge_m3s)),
    total_precip_mm = sum(precip_mm, na.rm = TRUE),
    maximum_precip_mm = max(precip_mm, na.rm = TRUE),
    maximum_precip_time = time[which.max(precip_mm)],
    peak_hourly_discharge_m3s = max(discharge_m3s, na.rm = TRUE),
    peak_hourly_discharge_time = time[which.max(discharge_m3s)]
  )

#-----------------------------------------------------------------
## next code block

