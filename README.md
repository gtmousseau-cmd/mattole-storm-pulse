# Storm Pulse Through the Mattole Creek Synthetic Watershed

## Project overview

This project models the movement of an effective-precipitation pulse through a synthetic, one-dimensional stream network for the Mattole Creek watershed upstream of USGS monitoring location `USGS-11469000`.

The project combines precipitation, observed discharge, watershed boundary information, synthetic stream-network geometry, Strahler stream order, reach length, directed slope, and assumed travel times.

The final products include:

- A Quarto HTML methods and results report
- A focused storm-pulse animation
- Processed precipitation and discharge datasets
- A synthetic stream-network attribute table
- R scripts documenting the analysis workflow

All timestamps were handled in Coordinated Universal Time (UTC).

## Selected storm event

Precipitation events were separated using a minimum rainfall gap of 24 hours. A total of 1,263 candidate precipitation events were evaluated.

Candidate events were ranked by total precipitation and screened for discharge continuity. Events with discharge sampling gaps greater than 15 minutes were excluded from consideration as complete events.

Event 110 was selected as the largest complete precipitation event.

The selected event:

- Began: December 9, 2002 at 10:00 UTC
- Ended: December 22, 2002 at 14:00 UTC
- Duration: approximately 13.17 days
- Total precipitation: approximately 34.25 inches, or 869.95 mm
- Maximum hourly precipitation: 25.65 mm/hour at December 16, 2002 at 07:00 UTC
- Original 15-minute discharge peak: approximately 41,600 cubic feet per second at approximately 11:15 UTC
- Peak hourly-mean discharge: approximately 1,139.05 cubic meters per second at December 16, 2002 at 11:00 UTC
- Rainfall-to-discharge lag: approximately 4 hours

The report uses the hourly-mean discharge series after aggregating the original 15-minute observations.

## Data sources

### Precipitation

Precipitation data were obtained from:

- Western Regional Climate Center sub-daily station archive:  
  https://wrcc.app/stations/sub-daily
- California Department of Water Resources CDEC:  
  https://cdec.water.ca.gov/dynamicapp/QueryDaily?s=HNY&d=2026-11-26T03:57

The precipitation stations were:

- `PTEC1`: Cooskie Mountain
- `HONC1`: Honeydew

Cooskie Mountain data were downloaded for individual years from 2000 through 2025, generally covering January 1 through December 31 where data were available. These annual files were combined into a single CSV dataset.

The two-gauge precipitation workflow combined records from `PTEC1` (Cooskie Mountain) and `HONC1` (Honeydew). The CSV metadata identify 2,144 `HONC1` records as `filled_from_PTEC1`, indicating that Cooskie Mountain records were used to supplement Honeydew records where gaps occurred.

The combined precipitation dataset covers January 2, 2000 through November 26, 2026.

### Discharge

Discharge data were obtained from the USGS monitoring location:

https://waterdata.usgs.gov/monitoring-location/USGS-11469000

The USGS Water Data download service was also used:

https://api.waterdata.usgs.gov/download/

The discharge dataset used parameter code `00060`.

The raw discharge data consisted of 15-minute observations in cubic feet per second. Four 15-minute observations were aggregated into hourly means and converted to cubic meters per second.

The conversion was:

```text
1 cubic foot per second =
0.028316846592 cubic meters per second
```

The selected event had no missing discharge values and a maximum discharge sampling gap of 15 minutes.

No baseflow separation was performed. The hydrograph therefore represents observed discharge at the USGS gage.

### Watershed and elevation data

The watershed boundary and approximate gage location were obtained using USGS StreamStats:

https://streamstats.usgs.gov/ss/

The projected gage coordinates used in the workflow were:

```text
x = 390934.2877
y = 4463375.00024
```

The network coordinate reference system was NAD83 / UTM Zone 10N.

The ArcGIS Near tool was used to identify the nearest synthetic stream reach to the gage point. This procedure identified `reach_id = 9413` as the modeled outlet/gage reach used for routing.

Elevation and LiDAR data were obtained from the U.S. Geological Survey National Map LiDAR Explorer:

https://apps.nationalmap.gov/lidar-explorer/

Google Earth Pro was used as a supporting geographic visualization and review tool.

## Analysis workflow

The analysis was completed in the following sequence:

1. Download and combine Cooskie Mountain precipitation records.
2. Obtain Honeydew precipitation records for the paired-gauge workflow.
3. Download USGS discharge observations for `USGS-11469000`.
4. Check timestamps, missing values, duplicate records, and sampling intervals.
5. Aggregate 15-minute discharge data into hourly means.
6. Convert precipitation to millimeters.
7. Identify candidate precipitation events using a 24-hour rainfall-gap rule.
8. Screen candidate events for discharge continuity.
9. Select Event 110 as the largest complete event.
10. Calculate effective precipitation using a fixed runoff coefficient.
11. Prepare the synthetic stream network and reach attributes.
12. Use the ArcGIS Near tool to identify the modeled gage/outlet reach.
13. Extract upstream and downstream endpoint elevations.
14. Calculate directed slopes from endpoint elevations and reach lengths.
15. Calculate cumulative reach travel times.
16. Render the focused storm-pulse animation.
17. Document the methods, results, assumptions, and limitations in Quarto.

## Effective precipitation

Effective precipitation was calculated using a fixed basin-wide runoff coefficient of `0.119`.

```text
Effective precipitation =
observed precipitation × 0.119
```

The selected event contained:

- Total storm precipitation: `869.95 mm`
- Total effective precipitation: `103.52 mm`
- Maximum effective precipitation: `3.05 mm`
- Maximum effective-precipitation time: December 16, 2002 at 07:00 UTC

This coefficient is a simplified representation of direct storm runoff. Effective precipitation is therefore a modeled quantity rather than a direct observation.

## Synthetic stream network

The study area consists of one basin delineated upstream of `USGS-11469000`. Subbasins were not modeled.

The synthetic stream network contains 109,628 reach records and includes Strahler stream orders 1 through 8.

Each `reach_id` uniquely identifies one synthetic stream segment.

The `from_node` identifies the upstream endpoint node of a directed reach, and the `to_node` identifies its downstream endpoint node.

The modeled outlet/gage reach used for routing was:

```text
reach_id = 9413
```

Reach lengths were derived from the synthetic stream-network geometry. Reach lengths range from approximately 1.0 to 1,012.95 meters.

A 1-meter DEM was processed in ArcGIS Pro to support the synthetic stream-network and endpoint-elevation workflow. Upstream and downstream endpoint elevations were stored as `elev_up_m` and `elev_dn_m`.

Directed slope was calculated as:

```text
Directed decimal slope =
(upstream endpoint elevation − downstream endpoint elevation)
÷ reach length
```

Directed slope values range from 0 to 1.7033 as decimal slope, equivalent to approximately 0 to 170.33 percent slope.

The network contains 54,911 identified headwater reaches. Headwater reaches were identified as reaches whose `from_node` does not occur as another reach's `to_node`.

The network contained no duplicate reach IDs and no missing reach IDs or node values. The upstream-tracing workflow routed 98.56 percent of the reach records to the modeled outlet.

Network preparation and attribute calculations were completed using ArcGIS Pro Desktop and R.

## Routing and animation

The routing model assumes a mean stream velocity of:

```text
1.0 meter per second
```

Reach travel time was calculated as:

```text
Reach travel time =
reach length ÷ assumed mean stream velocity
```

At a junction, each upstream reach inherited the cumulative travel time associated with its downstream path and added its own reach travel time:

```text
Cumulative time to outlet =
current reach travel time + downstream cumulative travel time
```

The longest cumulative travel time in the routed network was approximately 31.13 hours.

Path-wise travel times were retained as continuous hour values in the routed reach table. For the hourly routing kernel, travel times were grouped into whole-hour delay bins using rounding.

During animation rendering, the effective-precipitation signal was sampled at the source time associated with each network point using linear interpolation. The precipitation signal was shifted backward according to each point's remaining travel time to the outlet.

The final animation displays a focused subset of the selected event:

- Begins 18 hours before peak effective precipitation
- Ends 30 hours after peak observed discharge
- Uses a one-dimensional synthetic stream network
- Shows inactive reaches in grey
- Shows active modeled water movement in blue
- Displays observed precipitation and effective precipitation
- Displays observed discharge at the USGS gage

The animation does not display the entire 13-day event. The focused window was selected to show the relative pre-event condition, precipitation pulse, and discharge response clearly.

The pre-event period provides visual context for the baseline flow condition. It is not a formal baseflow separation.

The model does not estimate physical velocity, local flow depth, or reach-scale discharge.

## Main project files

### R scripts

- `phase1_storm_selection.R`
- `phase2_prepare_event.R`
- `phase3_network_travel_time.R`
- `phase4_animation.R`

### Main data files

- `data/event_metrics.csv`
- `data/event_clean.csv`
- `data/mattole_reach_attributes.csv`
- `data/mattole_reaches_all.shp`
- `outputs/event_with_effective_precip.csv`
- `outputs/reaches_with_travel_time.csv`
- `outputs/routed_reaches.csv`

### Final products

- `index.qmd`
- `index.html`
- `figures/mattole_final_order_widths_high_resolution.gif` 

## Software

The project used:

- R
- RStudio
- ArcGIS Pro Desktop
- USGS StreamStats
- Google Earth Pro
- U.S. Geological Survey National Map LiDAR Explorer
- Western Regional Climate Center data services
- California Department of Water Resources CDEC
- USGS Water Data services

The main R packages used were:

- `tidyverse`
- `sf`
- `ggplot2`
- `patchwork`
- `gifski`
- `lubridate`
- `knitr`
- `scales`

ChatGPT was used as an AI-assisted tutor for code troubleshooting, organization, and documentation. All project decisions, data checks, code execution, output review, and final interpretation were completed and verified by the student.

## Assumptions and limitations

The analysis uses a fixed basin-wide runoff coefficient of `0.119`. This simplified coefficient does not explicitly model infiltration, interception, evapotranspiration, surface storage, soil moisture, groundwater exchange, or delayed subsurface flow.

The routing model uses an assumed mean stream velocity of `1.0 meter per second`. This is not a measured physical velocity.

The animation does not estimate discharge within individual reaches.

The animation is a one-dimensional routing visualization. It is not a flood-depth model, two-dimensional inundation model, hydraulic model, or predictive flood model.

No baseflow separation was performed. The discharge hydrograph represents observed discharge at the USGS gage, including the pre-event flow condition.

The animation shows only a focused portion of the selected event rather than the entire 13-day storm event.

The CSV metadata identify 2,144 `HONC1` records as `filled_from_PTEC1`. These supplemented records should be distinguished from directly observed station records when interpreting station-specific precipitation totals.

Honeydew and Cooskie Mountain records were combined in the paired-gauge workflow. The selected December 2002 event was represented by the available Cooskie Mountain precipitation records.

The synthetic stream network depends on the watershed boundary, elevation data, stream-network extraction, reach geometry, and processing decisions used during the project.

The modeled travel times depend on the assumed velocity and reach lengths. Changing the assumed velocity would change the timing of the modeled pulse.

## Reproducibility

To reproduce the analysis:

1. Place the required input files in the appropriate `data/` directory.
2. Open the project in RStudio.
3. Set the working directory to the project root.
4. Run the scripts in this order:

```text
phase1_storm_selection.R
phase2_prepare_event.R
phase3_network_travel_time.R
phase4_animation.R
```

5. Render `index.qmd` using Quarto in RStudio.
6. Review the resulting `index.html`.
7. Confirm that the final animation exists in the `figures/` directory.

The Quarto report documents the data sources, processing steps, calculations, results, assumptions, and limitations in greater detail.

### Local-only files

The complete `mattole_reaches_all` shapefile dataset is retained in the local project archive because `data/mattole_reaches_all.shp` exceeds GitHub's web-upload limit.

The local shapefile dataset includes:

- `mattole_reaches_all.shp`
- `mattole_reaches_all.shx`
- `mattole_reaches_all.dbf`
- `mattole_reaches_all.prj`
- `mattole_reaches_all.cpg`
- `mattole_reaches_all.sbn`
- `mattole_reaches_all.sbx`

The processed reach-attribute CSV is included in the repository.

One processed routing-output CSV exceeded GitHub’s 25 MB web-upload limit and is retained in the local project archive.

The complete high-resolution animation output is:

- `figures/mattole_final_order_widths_high_resolution.gif`

The animation is also embedded in `index.html` for web viewing. The report, README, R scripts, and smaller processed data files are included in the GitHub repository. The complete shapefile and routing-output files remain available in the local project archive.
