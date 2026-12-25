library(readr)
library(dplyr)
library(lubridate)

precip_raw <- read_csv(
  "data/precipitation.csv",
  show_col_types = FALSE
)

discharge_raw <- read_csv(
  "data/discharge.csv",
  show_col_types = FALSE
)

event_metrics <- read_csv(
  "data/event_metrics.csv",
  show_col_types = FALSE
)

names(precip_raw)
glimpse(precip_raw)
head(precip_raw)

names(discharge_raw)
glimpse(discharge_raw)
head(discharge_raw)

names(event_metrics)
glimpse(event_metrics)
head(event_metrics)

##next section of code -- confirm timestamps, hourly precip, etc.
# Basic time coverage and time-zone checks
range(precip_raw$datetime, na.rm = TRUE)
range(discharge_raw$time, na.rm = TRUE)

attr(precip_raw$datetime, "tzone")
attr(discharge_raw$time, "tzone")

# Number of records by precipitation station
precip_raw |>
  count(station)

# Missing values
precip_raw |>
  summarise(
    missing_datetime = sum(is.na(datetime)),
    missing_precip = sum(is.na(precip_in))
  )

discharge_raw |>
  summarise(
    missing_time = sum(is.na(time)),
    missing_discharge = sum(is.na(value))
  )

# Duplicate timestamps within each precipitation station
precip_raw |>
  count(station, datetime) |>
  filter(n > 1)

# Duplicate discharge timestamps
discharge_raw |>
  count(time) |>
  filter(n > 1)

# Time-step diagnostics for precipitation by station
precip_raw |>
  arrange(station, datetime) |>
  group_by(station) |>
  summarise(
    minimum_step = min(diff(datetime), na.rm = TRUE),
    median_step = median(diff(datetime), na.rm = TRUE),
    maximum_step = max(diff(datetime), na.rm = TRUE)
  )

# Time-step diagnostics for discharge
discharge_raw |>
  arrange(time) |>
  summarise(
    minimum_step = min(diff(time), na.rm = TRUE),
    median_step = median(diff(time), na.rm = TRUE),
    maximum_step = max(diff(time), na.rm = TRUE)
  )

# Candidate events ranked by total precipitation
event_metrics |>
  arrange(desc(total_precipitation_in)) |>
  select(
    event_id,
    event_start,
    event_end,
    total_precipitation_in,
    precipitation_peak_time,
    peak_precipitation_in,
    discharge_peak_time,
    discharge_peak_cfs,
    lag_hours,
    runoff_ratio
  ) |>
  slice_head(n = 10)

## NEXT BLOCK:Check discharge continuity for every event
# Check the distribution of discharge sampling intervals
discharge_steps <- discharge_raw |>
  arrange(time) |>
  mutate(
    step_minutes = as.numeric(
      difftime(time, lag(time), units = "mins")
    )
  ) |>
  filter(!is.na(step_minutes)) |>
  count(step_minutes, sort = TRUE)

discharge_steps

## next block -- rank completeness by total precip
# Ensure discharge timestamps are sorted
discharge_times <- sort(discharge_raw$time)

# Find the largest time interval inside an event
max_gap_minutes <- function(times, start_time, end_time) {
  times_numeric <- as.numeric(times)
  start_numeric <- as.numeric(start_time)
  end_numeric <- as.numeric(end_time)
  
  first_index <- findInterval(start_numeric - 1, times_numeric) + 1
  last_index <- findInterval(end_numeric, times_numeric)
  
  if (first_index > last_index) {
    return(Inf)
  }
  
  event_times <- times[first_index:last_index]
  
  # Include the event boundaries in the gap check
  boundary_times <- sort(c(start_time, event_times, end_time))
  
  max(
    as.numeric(
      difftime(
        boundary_times[-1],
        boundary_times[-length(boundary_times)],
        units = "mins"
      )
    ),
    na.rm = TRUE
  )
}

# Check discharge continuity for every precipitation-defined event
event_discharge_completeness <- event_metrics |>
  mutate(
    maximum_discharge_gap_minutes = vapply(
      seq_len(n()),
      function(i) {
        max_gap_minutes(
          discharge_times,
          event_start[i],
          event_end[i]
        )
      },
      numeric(1)
    ),
    discharge_complete =
      maximum_discharge_gap_minutes <= 15
  )

# Rank complete events by total precipitation
complete_events <- event_discharge_completeness |>
  filter(discharge_complete) |>
  arrange(desc(total_precipitation_in))

complete_events |>
  select(
    event_id,
    event_start,
    event_end,
    total_precipitation_in,
    peak_precipitation_in,
    precipitation_peak_time,
    discharge_peak_time,
    discharge_peak_cfs,
    lag_hours,
    maximum_discharge_gap_minutes,
    discharge_complete
  ) |>
  slice_head(n = 10)

## next block: run verification code
# Identify the leading complete event
selected_event <- complete_events |>
  slice_head(n = 1)

selected_event

## Next block
# Compare the largest event overall with the largest event without discharge gaps
event_discharge_completeness |>
  filter(event_id %in% c(247, 110)) |>
  select(
    event_id,
    event_start,
    event_end,
    total_precipitation_in,
    maximum_discharge_gap_minutes,
    discharge_complete
  )

## next block
selected_start <- selected_event$event_start
selected_end <- selected_event$event_end

selected_precip <- precip_raw |>
  filter(
    datetime >= selected_start,
    datetime <= selected_end
  ) |>
  arrange(station, datetime)

selected_discharge <- discharge_raw |>
  filter(
    time >= selected_start,
    time <= selected_end
  ) |>
  arrange(time)

selected_precip |>
  group_by(station) |>
  summarise(
    records = n(),
    missing_precip = sum(is.na(precip_in)),
    minimum_step_hours = min(
      as.numeric(difftime(datetime, lag(datetime), units = "hours")),
      na.rm = TRUE
    ),
    maximum_step_hours = max(
      as.numeric(difftime(datetime, lag(datetime), units = "hours")),
      na.rm = TRUE
    ),
    maximum_hourly_precip_in = max(precip_in, na.rm = TRUE)
  )

selected_discharge |>
  summarise(
    records = n(),
    missing_discharge = sum(is.na(value)),
    maximum_step_minutes = max(
      as.numeric(difftime(time, lag(time), units = "mins")),
      na.rm = TRUE
    ),
    peak_discharge_cfs = max(value, na.rm = TRUE),
    peak_discharge_time = time[which.max(value)]
  )

## Next block -- print complete selected event result
# Print the complete selected-event result
print(selected_event, width = Inf)

# Show how many precipitation records came from each station
selected_precip |>
  count(station)

# Show overall coverage by precipitation station
precip_raw |>
  group_by(station) |>
  summarise(
    first_record = min(datetime),
    last_record = max(datetime),
    total_records = n(),
    .groups = "drop"
  )

# Check whether HONC1 has any records near the selected event
precip_raw |>
  filter(
    datetime >= selected_start - hours(24),
    datetime <= selected_end + hours(24)
  ) |>
  count(station)

# Show all selected-event metrics without truncation
event_metrics |>
  filter(event_id == selected_event$event_id) |>
  print(width = Inf)

#-----------------
## NEXT CODE BLOCK
# Save the selected precipitation event
event_precipitation <- selected_precip |>
  mutate(event_id = selected_event$event_id) |>
  select(
    event_id,
    station,
    network,
    datetime,
    precip_in,
    data_status
  )

write_csv(
  event_precipitation,
  "data/event.csv"
)

# Save the matching discharge period separately
event_discharge <- selected_discharge |>
  mutate(event_id = selected_event$event_id) |>
  select(
    event_id,
    time,
    value,
    unit_of_measure
  )

write_csv(
  event_discharge,
  "data/event_discharge.csv"
)

# Verify both files were created
file.exists("data/event.csv")
file.exists("data/event_discharge.csv")

head(event_precipitation)
head(event_discharge)

# ------------------------------------------
## Next code block

