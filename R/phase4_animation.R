# ============================================================
# PHASE 4: SHORT, PEAK-FOCUSED STORM-WINDOW ANIMATION
# HIGH-RESOLUTION / SMOOTH VERSION
# ============================================================

library(tidyverse)
library(sf)
library(ggplot2)
library(patchwork)
library(gifski)

setwd("D:/mattole-storm-pulse")

gage_id <- "USGS-11469000"

# ------------------------------------------------------------
# Load data
# ------------------------------------------------------------

event <- read_csv(
  "outputs/event_with_effective_precip.csv",
  show_col_types = FALSE
) %>%
  arrange(time)

stopifnot(
  all(
    c(
      "effective_precip_mm",
      "precip_mm",
      "discharge_m3s"
    ) %in% names(event)
  )
)

reach_geometry <- st_read(
  "data/mattole_reaches_all.shp",
  quiet = TRUE
)

routed_reaches <- read_csv(
  "outputs/routed_reaches.csv",
  show_col_types = FALSE
)

routed_geometry <- reach_geometry %>%
  inner_join(
    routed_reaches %>%
      select(
        reach_id,
        travel_time_hr,
        time_to_outlet_hr
      ),
    by = "reach_id"
  ) %>%
  mutate(
    strahler_num = as.numeric(strahler_o)
  )

# ------------------------------------------------------------
# Gage location and label
# ------------------------------------------------------------

gage_x <- 390934.2877
gage_y <- 4463375.00024

gage_point <- st_as_sf(
  tibble(
    x = gage_x,
    y = gage_y
  ),
  coords = c("x", "y"),
  crs = st_crs(routed_geometry)
)

gage_label_x <- gage_x - 1000
gage_label_y <- gage_y + 2600

gage_label_point <- st_as_sf(
  tibble(
    label = paste(
      "USGS gage",
      gage_id,
      sep = "\n"
    ),
    x = gage_label_x,
    y = gage_label_y
  ),
  coords = c("x", "y"),
  crs = st_crs(routed_geometry)
)

gage_leader <- st_sf(
  geometry = st_sfc(
    st_linestring(
      matrix(
        c(
          gage_x,
          gage_y,
          gage_label_x,
          gage_label_y
        ),
        ncol = 2,
        byrow = TRUE
      )
    ),
    crs = st_crs(routed_geometry)
  )
)

# ------------------------------------------------------------
# Select event peaks
# ------------------------------------------------------------

full_peak_precip_time <- event %>%
  slice_max(
    effective_precip_mm,
    n = 1,
    with_ties = FALSE
  ) %>%
  pull(time)

full_peak_discharge_time <- event %>%
  slice_max(
    discharge_m3s,
    n = 1,
    with_ties = FALSE
  ) %>%
  pull(time)

# ------------------------------------------------------------
# Prepare network
# ------------------------------------------------------------

map_base <- routed_geometry %>%
  st_simplify(
    dTolerance = 20,
    preserveTopology = FALSE
  )

map_background <- map_base %>%
  summarise(
    do_union = FALSE
  )

# Denser spatial sampling for smoother stream-network motion
sample_fractions <- seq(
  0,
  1,
  length.out = 21
)

sampled_geometry <- st_line_sample(
  st_geometry(routed_geometry),
  sample = sample_fractions
) %>%
  st_cast("POINT")

pulse_points <- st_sf(
  reach_id = rep(
    routed_geometry$reach_id,
    each = length(sample_fractions)
  ),
  fraction = rep(
    sample_fractions,
    times = nrow(routed_geometry)
  ),
  geometry = sampled_geometry
) %>%
  left_join(
    routed_geometry %>%
      st_drop_geometry() %>%
      select(
        reach_id,
        strahler_num,
        travel_time_hr,
        time_to_outlet_hr
      ),
    by = "reach_id"
  ) %>%
  mutate(
    point_time_to_outlet_hr = pmax(
      time_to_outlet_hr -
        fraction * travel_time_hr,
      0
    )
  )

max_time_hr <- ceiling(
  max(
    pulse_points$point_time_to_outlet_hr,
    na.rm = TRUE
  )
)

# ------------------------------------------------------------
# Define focused event window
# ------------------------------------------------------------

pre_peak_hours <- 18
post_peak_hours <- 30

pulse_start <- max(
  min(event$time),
  full_peak_precip_time -
    pre_peak_hours * 3600
)

pulse_end <- min(
  max(event$time),
  full_peak_discharge_time +
    post_peak_hours * 3600
)

event_focus <- event %>%
  filter(
    time >= pulse_start,
    time <= pulse_end
  ) %>%
  arrange(time) %>%
  mutate(
    dt_seconds = c(
      0,
      diff(as.numeric(time))
    ),
    discharge_volume_m3 =
      discharge_m3s * dt_seconds,
    cumulative_discharge_volume_m3 =
      cumsum(discharge_volume_m3)
  )

# ------------------------------------------------------------
# Recalculate selected-window statistics
# ------------------------------------------------------------

peak_precip_record <- event_focus %>%
  slice_max(
    effective_precip_mm,
    n = 1,
    with_ties = FALSE
  )

peak_discharge_record <- event_focus %>%
  slice_max(
    discharge_m3s,
    n = 1,
    with_ties = FALSE
  )

peak_precip_time <- peak_precip_record$time
peak_discharge_time <- peak_discharge_record$time

lag_hours <- as.numeric(
  difftime(
    peak_discharge_time,
    peak_precip_time,
    units = "hours"
  )
)

window_duration_hours <- as.numeric(
  difftime(
    pulse_end,
    pulse_start,
    units = "hours"
  )
)

window_duration_days <- window_duration_hours / 24

total_discharge_volume_m3 <- max(
  event_focus$cumulative_discharge_volume_m3,
  na.rm = TRUE
)

event_definition <-
  "Event definition: precipitation events separated by rainfall gaps of at least 24 hours"

event_window_note <- paste(
  "Animation window: focused subset of the 24-hour-gap-defined event;",
  "18 hours before peak precipitation through 30 hours after peak discharge"
)

# ------------------------------------------------------------
# High-resolution animation time axis
# ------------------------------------------------------------

frame_times <- seq(
  from = pulse_start,
  to = pulse_end,
  by = "1 hour"
)

frame_times <- sort(
  unique(
    c(
      frame_times,
      pulse_end
    )
  )
)

x_limits <- c(
  pulse_start,
  pulse_end
)

map_bbox <- st_bbox(map_base)

event_time_numeric <- as.numeric(
  event_focus$time
)

pulse_threshold <- 0.05

# ------------------------------------------------------------
# Stable colors
# ------------------------------------------------------------

order_colors <- c(
  "1" = "#C6DBEF",
  "2" = "#9ECAE1",
  "3" = "#6BAED6",
  "4" = "#4292C6",
  "5" = "#2171B5",
  "6" = "#08519C",
  "7" = "#084594",
  "8" = "#08306B"
)

inactive_color <- "grey72"

# ------------------------------------------------------------
# Prepare output directory
# ------------------------------------------------------------

frame_dir <- file.path(
  tempdir(),
  paste0(
    "mattole_high_resolution_frames_",
    Sys.getpid()
  )
)

dir.create(
  frame_dir,
  showWarnings = FALSE,
  recursive = TRUE
)

# ------------------------------------------------------------
# Render frames
# ------------------------------------------------------------

purrr::walk2(
  frame_times,
  seq_along(frame_times),
  function(frame_time, frame_number) {
    
    current_index <- which.min(
      abs(
        as.numeric(
          difftime(
            event_focus$time,
            frame_time,
            units = "secs"
          )
        )
      )
    )
    
    current_volume_m3 <-
      event_focus$cumulative_discharge_volume_m3[
        current_index
      ]
    
    current_volume_fraction <- min(
      max(
        current_volume_m3 /
          total_discharge_volume_m3,
        0
      ),
      1
    )
    
    # ----------------------------------------------------------
    # Active network
    # ----------------------------------------------------------
    
    point_source_time_numeric <- as.numeric(frame_time) -
      (
        max_time_hr -
          pulse_points$point_time_to_outlet_hr
      ) * 3600
    
    point_source_precip <- approx(
      x = event_time_numeric,
      y = event_focus$effective_precip_mm,
      xout = point_source_time_numeric,
      rule = 1
    )$y
    
    pulse_active <- pulse_points %>%
      mutate(
        source_precip_mm = point_source_precip,
        active_color = unname(
          order_colors[
            as.character(strahler_num)
          ]
        )
      ) %>%
      filter(
        !is.na(source_precip_mm),
        source_precip_mm >= pulse_threshold
      )
    
    active_ids <- unique(
      pulse_active$reach_id
    )
    
    active_lines <- map_base %>%
      filter(
        reach_id %in% active_ids
      ) %>%
      mutate(
        active_color = unname(
          order_colors[
            as.character(strahler_num)
          ]
        )
      )
    
    # ----------------------------------------------------------
    # Progress bar
    # ----------------------------------------------------------
    
    progress_ticks <- seq(
      0,
      1,
      by = 0.25
    )
    
    progress_labels_time <- paste0(
      round(
        progress_ticks *
          window_duration_hours
      ),
      " h"
    )
    
    progress_labels_volume <- scales::label_number(
      scale = 1e-9,
      suffix = " B m3",
      accuracy = 0.1
    )(
      progress_ticks *
        total_discharge_volume_m3
    )
    
    progress_plot <- ggplot() +
      geom_rect(
        aes(
          xmin = 0,
          xmax = 1,
          ymin = 0.42,
          ymax = 0.58
        ),
        fill = "grey90",
        color = "grey55",
        linewidth = 0.35
      ) +
      geom_rect(
        aes(
          xmin = 0,
          xmax = current_volume_fraction,
          ymin = 0.42,
          ymax = 0.58
        ),
        fill = "#08519C",
        color = NA
      ) +
      geom_point(
        aes(
          x = current_volume_fraction,
          y = 0.50
        ),
        shape = 21,
        size = 2.2,
        fill = "white",
        color = "#08306B",
        stroke = 0.7
      ) +
      geom_text(
        data = tibble(
          x = progress_ticks,
          label = progress_labels_time
        ),
        aes(
          x = x,
          y = 0.22,
          label = label
        ),
        size = 2.2
      ) +
      geom_text(
        data = tibble(
          x = progress_ticks,
          label = progress_labels_volume
        ),
        aes(
          x = x,
          y = 0.79,
          label = label
        ),
        size = 2.1
      ) +
      annotate(
        "text",
        x = 0.5,
        y = 1.05,
        label = paste(
          "Cumulative observed discharge volume —",
          gage_id
        ),
        fontface = "bold",
        size = 2.8
      ) +
      annotate(
        "text",
        x = 0.5,
        y = -0.02,
        label = paste(
          "Elapsed animation time:",
          format(
            frame_time,
            "%Y-%m-%d %H:%M UTC"
          ),
          "| Bar fill = cumulative discharge volume"
        ),
        size = 2.2
      ) +
      coord_cartesian(
        xlim = c(0, 1),
        ylim = c(-0.12, 1.15),
        clip = "off"
      ) +
      theme_void() +
      theme(
        plot.margin = margin(
          4,
          12,
          8,
          12
        )
      )
    
    # ----------------------------------------------------------
    # Stream network map
    # ----------------------------------------------------------
    
    map_plot <- ggplot() +
      geom_sf(
        data = map_background,
        color = inactive_color,
        linewidth = 0.16,
        alpha = 0.95
      ) +
      geom_sf(
        data = active_lines,
        aes(
          color = active_color,
          linewidth = strahler_num
        ),
        alpha = 0.98,
        show.legend = FALSE
      ) +
      geom_sf(
        data = pulse_active,
        aes(
          color = active_color
        ),
        size = 0.35,
        alpha = 0.95,
        show.legend = FALSE
      ) +
      geom_sf(
        data = gage_leader,
        color = "#E34A33",
        linewidth = 0.45
      ) +
      geom_sf(
        data = gage_point,
        shape = 21,
        size = 3.4,
        fill = "#E34A33",
        color = "white",
        stroke = 0.8
      ) +
      geom_sf_label(
        data = gage_label_point,
        aes(label = label),
        size = 2.3,
        linewidth = 0.25,
        fill = "white",
        color = "#333333",
        alpha = 0.95
      ) +
      scale_color_identity() +
      scale_linewidth_continuous(
        range = c(0.12, 1.80),
        guide = "none"
      ) +
      coord_sf(
        xlim = c(
          map_bbox["xmin"],
          map_bbox["xmax"]
        ),
        ylim = c(
          map_bbox["ymin"],
          map_bbox["ymax"]
        ),
        expand = FALSE,
        clip = "off"
      ) +
      labs(
        title = "Modeled storm pulse",
        subtitle = paste(
          "Grey = inactive network;",
          "blue = active water moving toward higher-order streams"
        )
      ) +
      theme_void() +
      theme(
        plot.title = element_text(
          size = 11,
          face = "bold",
          margin = margin(
            b = 1
          )
        ),
        plot.subtitle = element_text(
          size = 7.5,
          margin = margin(
            b = 2
          )
        ),
        plot.margin = margin(
          0,
          5,
          2,
          5
        )
      )
    
    # ----------------------------------------------------------
    # Strahler legend
    # ----------------------------------------------------------
    
    legend_data <- tibble(
      order = 1:8,
      y = 8:1,
      x_start = 0.1,
      x_end = 0.85,
      label = paste(
        "Order",
        1:8
      )
    )
    
    inactive_legend <- tibble(
      y = 9,
      x_start = 0.1,
      x_end = 0.85,
      label = "Inactive stream"
    )
    
    strahler_legend <- ggplot() +
      geom_segment(
        data = inactive_legend,
        aes(
          x = x_start,
          xend = x_end,
          y = y,
          yend = y
        ),
        color = inactive_color,
        linewidth = 0.25
      ) +
      geom_text(
        data = inactive_legend,
        aes(
          x = 1.0,
          y = y,
          label = label
        ),
        hjust = 0,
        size = 2.4
      ) +
      geom_segment(
        data = legend_data,
        aes(
          x = x_start,
          xend = x_end,
          y = y,
          yend = y,
          color = factor(order),
          linewidth = order
        )
      ) +
      geom_text(
        data = legend_data,
        aes(
          x = 1.0,
          y = y,
          label = label
        ),
        hjust = 0,
        size = 2.4
      ) +
      scale_color_manual(
        values = order_colors,
        guide = "none"
      ) +
      scale_linewidth_continuous(
        range = c(0.22, 1.25),
        guide = "none"
      ) +
      annotate(
        "text",
        x = 0.1,
        y = 9.8,
        label = "Stream Network\nStrahler Order",
        hjust = 0,
        fontface = "bold",
        size = 3.0
      ) +
      coord_cartesian(
        xlim = c(0, 2.4),
        ylim = c(0.3, 10.1),
        clip = "off"
      ) +
      theme_void() +
      theme(
        plot.margin = margin(
          10,
          5,
          5,
          2
        )
      )
    
    # ----------------------------------------------------------
    # Precipitation graph
    # ----------------------------------------------------------
    
    precip_plot <- ggplot(
      event_focus,
      aes(x = time)
    ) +
      geom_col(
        aes(
          y = precip_mm,
          fill = "Observed precipitation"
        ),
        width = 3600,
        alpha = 0.65
      ) +
      geom_col(
        aes(
          y = effective_precip_mm,
          fill = "Effective precipitation"
        ),
        width = 3600,
        alpha = 0.95
      ) +
      geom_vline(
        xintercept = as.numeric(frame_time),
        color = "#08306B",
        linetype = "dashed",
        linewidth = 0.75
      ) +
      geom_point(
        data = peak_precip_record,
        aes(
          x = time,
          y = effective_precip_mm
        ),
        shape = 21,
        size = 2.5,
        fill = "white",
        color = "#08306B",
        stroke = 0.8
      ) +
      scale_fill_manual(
        values = c(
          "Observed precipitation" = "#9ECAE1",
          "Effective precipitation" = "#2171B5"
        ),
        name = NULL
      ) +
      scale_x_datetime(
        limits = x_limits,
        date_labels = "%b %d\n%H:%M"
      ) +
      labs(
        title = "Precipitation",
        subtitle = paste(
          "\u25EF Fixed event peak",
          "| \u2507 Animation time",
          "| Cooskie Mountain, CA RAWS station"
        ),
        x = "Time (UTC)",
        y = "Precipitation (mm/hr)"
      ) +
      theme_minimal(base_size = 8) +
      theme(
        legend.position = "bottom",
        plot.title = element_text(
          face = "bold",
          size = 9
        ),
        plot.subtitle = element_text(
          size = 7.5,
          face = "bold",
          color = "#08306B"
        ),
        axis.title.x = element_text(
          size = 7
        ),
        axis.title.y = element_text(
          size = 7
        ),
        plot.margin = margin(
          5,
          8,
          2,
          5
        )
      )
    
    # ----------------------------------------------------------
    # Discharge graph
    # ----------------------------------------------------------
    
    discharge_plot <- ggplot(
      event_focus,
      aes(
        x = time,
        y = discharge_m3s
      )
    ) +
      geom_area(
        fill = "#9ECAE1",
        alpha = 0.65
      ) +
      geom_line(
        color = "#08519C",
        linewidth = 0.75
      ) +
      geom_vline(
        xintercept = as.numeric(frame_time),
        color = "#08306B",
        linetype = "dashed",
        linewidth = 0.75
      ) +
      geom_point(
        data = peak_discharge_record,
        aes(
          x = time,
          y = discharge_m3s
        ),
        shape = 21,
        size = 2.5,
        fill = "white",
        color = "#08306B",
        stroke = 0.8
      ) +
      scale_x_datetime(
        limits = x_limits,
        date_labels = "%b %d\n%H:%M"
      ) +
      labs(
        title = "Discharge",
        subtitle = paste(
          "\u25EF Fixed event peak",
          "| \u2507 Animation time",
          "| Mattole R NR Petrolia CA - USGS-11469000"
        ),
        x = "Time (UTC)",
        y = "Discharge (m³/s)"
      ) +
      theme_minimal(base_size = 8) +
      theme(
        plot.title = element_text(
          face = "bold",
          size = 8.5
        ),
        plot.subtitle = element_text(
          size = 7.5,
          face = "bold",
          color = "#08306B"
        ),
        axis.title.x = element_text(
          size = 7
        ),
        axis.title.y = element_text(
          size = 7
        ),
        plot.margin = margin(
          2,
          8,
          2,
          5
        )
      )
    
    # ----------------------------------------------------------
    # Observed discharge line key
    # ----------------------------------------------------------
    
    discharge_line_key <- ggplot() +
      geom_segment(
        aes(
          x = 0.15,
          xend = 0.40,
          y = 0.5,
          yend = 0.5
        ),
        color = "#08519C",
        linewidth = 0.9
      ) +
      annotate(
        "text",
        x = 0.46,
        y = 0.5,
        label = "Observed discharge",
        hjust = 0,
        size = 2.3
      ) +
      coord_cartesian(
        xlim = c(0, 1),
        ylim = c(0, 1),
        clip = "off"
      ) +
      theme_void() +
      theme(
        plot.margin = margin(
          0,
          8,
          4,
          5
        )
      )
    
    # ----------------------------------------------------------
    # Combine panels
    # ----------------------------------------------------------
    
    network_panel <- (
      map_plot | strahler_legend
    ) +
      plot_layout(
        widths = c(
          1.0,
          0.34
        )
      )
    
    left_panel <- (
      network_panel / progress_plot
    ) +
      plot_layout(
        heights = c(
          1,
          0.20
        )
      )
    
    discharge_panel <- (
      discharge_plot / discharge_line_key
    ) +
      plot_layout(
        heights = c(
          1,
          0.12
        )
      )
    
    combined_frame <- (
      left_panel |
        (precip_plot / discharge_panel)
    ) +
      plot_layout(
        widths = c(
          1.35,
          1
        )
      ) +
      plot_annotation(
        title = "Mattole Creek Modeled Storm Pulse: December 2002 Storm Event",
        subtitle = paste(
          "Created by: J. Mousseau, 23 December 2026 for GEOG 576: Advanced Watershed Analysis",
          "\n",
          event_definition,
          "\n",
          event_window_note,
          "\nPeak precipitation:",
          format(
            peak_precip_time,
            "%Y-%m-%d %H:%M UTC"
          ),
          "| Peak discharge:",
          format(
            peak_discharge_time,
            "%Y-%m-%d %H:%M UTC"
          ),
          "| Lag:",
          round(
            lag_hours,
            1
          ),
          "hours | Window duration:",
          round(
            window_duration_days,
            1
          ),
          "days"
        )
      ) &
      theme(
        plot.title = element_text(
          size = 14,
          face = "bold"
        ),
        plot.subtitle = element_text(
          size = 8.5
        ),
        plot.margin = margin(
          8,
          12,
          8,
          12
        )
      )
    
    # ----------------------------------------------------------
    # Save frame
    # ----------------------------------------------------------
    
    ggsave(
      filename = file.path(
        frame_dir,
        sprintf(
          "frame_%03d.png",
          frame_number
        )
      ),
      plot = combined_frame,
      width = 12,
      height = 8,
      dpi = 100,
      bg = "white"
    )
  }
)

# ------------------------------------------------------------
# Encode high-resolution GIF
# ------------------------------------------------------------

png_files <- list.files(
  frame_dir,
  pattern = "^frame_[0-9]+\\.png$",
  full.names = TRUE
)

png_files <- sort(png_files)

gifski::gifski(
  png_files,
  gif_file = "figures/mattole_final_order_widths_high_resolution.gif",
  width = 1200,
  height = 800,
  delay = 0.2,
  loop = TRUE
)

# Verify output
file.exists(
  "figures/mattole_final_order_widths_high_resolution.gif"
)
