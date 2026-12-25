library(tidyverse)

reaches <- read_csv("data/mattole_reach_attributes.csv")

glimpse(reaches)

#--------------------------------------------------------------
## next code block
# Basic validation
stopifnot(nrow(reaches) == 109628)

reaches %>%
  summarise(
    missing_length = sum(is.na(length_m)),
    missing_slope = sum(is.na(slope_dec)),
    min_order = min(strahler_order, na.rm = TRUE),
    max_order = max(strahler_order, na.rm = TRUE),
    min_slope = min(slope_dec, na.rm = TRUE),
    max_slope = max(slope_dec, na.rm = TRUE)
  )

# Assumed mean stream velocity for the routing model
velocity_m_s <- 1.0

# Length-based travel time for each reach
reaches <- reaches %>%
  mutate(
    velocity_m_s = velocity_m_s,
    travel_time_s = length_m / velocity_m_s,
    travel_time_hr = travel_time_s / 3600
  )

summary(reaches$travel_time_hr)

# Check the order-8 reaches
reaches %>%
  filter(strahler_order == 8) %>%
  summarise(
    n_reaches = n(),
    total_length_km = sum(length_m, na.rm = TRUE) / 1000,
    total_travel_time_hr = sum(travel_time_hr, na.rm = TRUE)
  )

# Save the processed reach table
write_csv(reaches, "outputs/reaches_with_travel_time.csv")

#------------------------------------------------------------------------
## Next code block!
# Travel-time sensitivity
velocity_scenarios <- tibble(
  velocity_m_s = c(0.5, 1.0, 2.0)
) %>%
  mutate(
    order8_travel_time_hr = sum(
      reaches$length_m[reaches$strahler_order == 8]
    ) / velocity_m_s / 3600
  )

velocity_scenarios

#---------------------------------------------------------------------------
## next code block
# Load the cleaned storm event
event <- read_csv("data/event_clean.csv")

# Basin-wide runoff coefficient
runoff_coefficient <- 0.119

event <- event %>%
  mutate(
    effective_precip_mm = precip_mm * runoff_coefficient,
    cumulative_effective_precip_mm = cumsum(effective_precip_mm)
  )

summary(event$effective_precip_mm)

write_csv(event, "outputs/event_with_effective_precip.csv")

#--------------------------------------------------------------------------
## Next code block!
library(ggplot2)

event_plot <- event %>%
  select(time, effective_precip_mm, discharge_m3s) %>%
  pivot_longer(
    cols = c(effective_precip_mm, discharge_m3s),
    names_to = "variable",
    values_to = "value"
  ) %>%
  ggplot(aes(x = time, y = value)) +
  geom_line(color = "steelblue", linewidth = 0.4) +
  facet_wrap(
    ~ variable,
    scales = "free_y",
    ncol = 1,
    labeller = as_labeller(c(
      effective_precip_mm = "Effective precipitation (mm/hour)",
      discharge_m3s = "Observed discharge (m³/s)"
    ))
  ) +
  labs(
    title = "Mattole Storm Event 110",
    x = NULL,
    y = NULL
  ) +
  theme_minimal()

event_plot

ggsave(
  "figures/event_effective_precipitation_discharge.png",
  event_plot,
  width = 10,
  height = 7,
  dpi = 300
)

#-----------------------------------------------------------
## next script block
# Modeled outlet reach identified in ArcGIS
outlet_reach_id <- 9413

outlet_reach <- reaches %>%
  filter(reach_id == outlet_reach_id)

outlet_reach %>%
  select(
    reach_id,
    from_node,
    to_node,
    strahler_order,
    length_m,
    slope_dec,
    slope_pct,
    travel_time_hr
  )

#----------------------------------------------------------
## next block -- diagnostic block
# Check connectivity around the modeled outlet reach
reaches %>%
  summarise(
    reaches_entering_from_node =
      sum(to_node == outlet_reach$from_node),
    reaches_leaving_to_node =
      sum(from_node == outlet_reach$to_node),
    reaches_entering_to_node =
      sum(to_node == outlet_reach$to_node),
    reaches_leaving_from_node =
      sum(from_node == outlet_reach$from_node)
  )
#------------------------------------------------
## next code block
# Trace all reaches upstream of the modeled outlet
trace_upstream_reaches <- function(start_node, reach_table) {
  
  frontier <- start_node
  visited_reaches <- numeric(0)
  upstream_ids <- numeric(0)
  
  while (length(frontier) > 0) {
    
    candidates <- reach_table %>%
      filter(
        to_node %in% frontier,
        !reach_id %in% visited_reaches
      )
    
    if (nrow(candidates) == 0) break
    
    upstream_ids <- c(upstream_ids, candidates$reach_id)
    visited_reaches <- c(visited_reaches, candidates$reach_id)
    frontier <- candidates$from_node
  }
  
  upstream_ids
}

# Find reaches upstream of the outlet reach
upstream_ids <- trace_upstream_reaches(
  start_node = outlet_reach$from_node,
  reach_table = reaches
)

# Include the outlet reach itself
modeled_basin_reaches <- reaches %>%
  filter(reach_id %in% c(outlet_reach_id, upstream_ids))

# Summarize the modeled routing network
modeled_basin_reaches %>%
  summarise(
    n_reaches = n(),
    total_length_km = sum(length_m, na.rm = TRUE) / 1000,
    total_travel_time_hr = sum(travel_time_hr, na.rm = TRUE),
    min_order = min(strahler_order, na.rm = TRUE),
    max_order = max(strahler_order, na.rm = TRUE)
  )

#-----------------------------------------------------------
## Next block
# Include the outlet reach itself
modeled_basin_reaches <- reaches %>%
  filter(reach_id %in% c(outlet_reach_id, upstream_ids))

# Summarize the modeled routing network
modeled_basin_reaches %>%
  summarise(
    n_reaches = n(),
    total_length_km = sum(length_m, na.rm = TRUE) / 1000,
    total_travel_time_hr = sum(travel_time_hr, na.rm = TRUE),
    min_order = min(strahler_order, na.rm = TRUE),
    max_order = max(strahler_order, na.rm = TRUE)
  )
#-------------------------------------------------------
## next code block
# Calculate path travel time from each upstream reach to the modeled outlet

routed_reaches <- outlet_reach %>%
  mutate(time_to_outlet_hr = travel_time_hr)

routed_ids <- outlet_reach_id

node_times <- tibble(
  node_id = outlet_reach$from_node,
  downstream_time_hr = outlet_reach$travel_time_hr
)

frontier <- outlet_reach$from_node

repeat {
  
  candidates <- reaches %>%
    filter(
      to_node %in% frontier,
      !reach_id %in% routed_ids
    ) %>%
    left_join(
      node_times,
      by = c("to_node" = "node_id")
    ) %>%
    filter(!is.na(downstream_time_hr)) %>%
    mutate(
      time_to_outlet_hr = travel_time_hr + downstream_time_hr
    )
  
  if (nrow(candidates) == 0) break
  
  routed_reaches <- bind_rows(routed_reaches, candidates)
  routed_ids <- c(routed_ids, candidates$reach_id)
  
  node_times <- bind_rows(
    node_times,
    candidates %>%
      transmute(
        node_id = from_node,
        downstream_time_hr = time_to_outlet_hr
      )
  ) %>%
    distinct(node_id, .keep_all = TRUE)
  
  frontier <- candidates$from_node
}

# Summarize actual path-wise travel times
routed_reaches %>%
  summarise(
    n_reaches = n(),
    max_travel_time_hr = max(time_to_outlet_hr, na.rm = TRUE),
    median_travel_time_hr = median(time_to_outlet_hr, na.rm = TRUE),
    outlet_travel_time_hr = first(time_to_outlet_hr)
  )

#-------------------------------------------------------------------------
## next section
write_csv(
  routed_reaches,
  "outputs/routed_reaches.csv"
)

#-----------------------------------------------------------------------
## next block
travel_time_by_order <- routed_reaches %>%
  group_by(strahler_order) %>%
  summarise(
    n_reaches = n(),
    median_travel_time_hr = median(time_to_outlet_hr, na.rm = TRUE),
    max_travel_time_hr = max(time_to_outlet_hr, na.rm = TRUE),
    .groups = "drop"
  )

travel_time_by_order

write_csv(
  travel_time_by_order,
  "outputs/travel_time_by_strahler_order.csv"
)

#---------------------------------------------------------------------------
## next block
# Create a length-weighted travel-time distribution
routing_kernel <- routed_reaches %>%
  mutate(
    delay_hr = round(time_to_outlet_hr)
  ) %>%
  group_by(delay_hr) %>%
  summarise(
    total_length_m = sum(length_m, na.rm = TRUE),
    .groups = "drop"
  ) %>%
  mutate(
    weight = total_length_m / sum(total_length_m)
  )

routing_kernel

#-------------------------------------------------------------------------

## next block
# Route effective precipitation through the modeled network
modeled_pulse <- event %>%
  select(time, effective_precip_mm) %>%
  crossing(routing_kernel) %>%
  mutate(
    arrival_time = time + delay_hr * 3600,
    contribution = effective_precip_mm * weight
  ) %>%
  group_by(time = arrival_time) %>%
  summarise(
    modeled_pulse_mm_hr = sum(contribution, na.rm = TRUE),
    .groups = "drop"
  ) %>%
  arrange(time)

write_csv(
  modeled_pulse,
  "outputs/modeled_network_pulse.csv"
)# Route effective precipitation through the modeled network
modeled_pulse <- event %>%
  select(time, effective_precip_mm) %>%
  crossing(routing_kernel) %>%
  mutate(
    arrival_time = time + delay_hr * 3600,
    contribution = effective_precip_mm * weight
  ) %>%
  group_by(time = arrival_time) %>%
  summarise(
    modeled_pulse_mm_hr = sum(contribution, na.rm = TRUE),
    .groups = "drop"
  ) %>%
  arrange(time)

write_csv(
  modeled_pulse,
  "outputs/modeled_network_pulse.csv"
)

#-----------------------------------------------------------------------
## Next block -- create the comparison plot: 
pulse_comparison <- modeled_pulse %>%
  left_join(
    event %>%
      select(time, effective_precip_mm, discharge_m3s),
    by = "time"
  ) %>%
  select(
    time,
    effective_precip_mm,
    modeled_pulse_mm_hr,
    discharge_m3s
  ) %>%
  pivot_longer(
    cols = c(
      effective_precip_mm,
      modeled_pulse_mm_hr,
      discharge_m3s
    ),
    names_to = "variable",
    values_to = "value"
  ) %>%
  ggplot(aes(x = time, y = value)) +
  geom_line(color = "steelblue", linewidth = 0.4, na.rm = TRUE) +
  facet_wrap(
    ~ variable,
    scales = "free_y",
    ncol = 1,
    labeller = as_labeller(c(
      effective_precip_mm = "Effective precipitation (mm/hour)",
      modeled_pulse_mm_hr = "Modeled network pulse (mm/hour)",
      discharge_m3s = "Observed discharge (m³/s)"
    ))
  ) +
  labs(
    title = "Modeled Network Pulse and Observed Storm Response",
    x = NULL,
    y = NULL
  ) +
  theme_minimal()

pulse_comparison

ggsave(
  "figures/modeled_network_pulse_comparison.png",
  pulse_comparison,
  width = 10,
  height = 9,
  dpi = 300
)

#-------------------------------------------------------------------------
## next block -- calculate and save modeled and observed peak timing
peak_summary <- bind_rows(
  event %>%
    slice_max(effective_precip_mm, n = 1, with_ties = FALSE) %>%
    transmute(
      signal = "Effective precipitation",
      peak_time = time,
      peak_value = effective_precip_mm
    ),
  
  modeled_pulse %>%
    slice_max(modeled_pulse_mm_hr, n = 1, with_ties = FALSE) %>%
    transmute(
      signal = "Modeled network pulse",
      peak_time = time,
      peak_value = modeled_pulse_mm_hr
    ),
  
  event %>%
    slice_max(discharge_m3s, n = 1, with_ties = FALSE) %>%
    transmute(
      signal = "Observed discharge",
      peak_time = time,
      peak_value = discharge_m3s
    )
)

peak_summary

#------------------------------------------------------------------
## next block
write_csv(
  peak_summary,
  "outputs/peak_timing_summary.csv"
)
#-------------------------------------------------------------------
