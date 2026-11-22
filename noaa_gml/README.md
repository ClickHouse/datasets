# NOAA GML — the Keeling curve and the global greenhouse-gas record

The numbers behind NOAA Global Monitoring Laboratory's
[Trends in CO2, CH4, N2O and SF6](https://gml.noaa.gov/ccgg/trends/): carbon dioxide at Mauna Loa
since March 1958, and global averages of the four gases from GML's cooperative air-sampling
network — CO2 since 1979, methane since 1983, SF6 since 1997, nitrous oxide since 2001. Monthly
and annual means, annual growth rates, the deseasonalised trend, and daily and weekly Mauna Loa
measurements up to the last few days.

- Source: [gml.noaa.gov/ccgg/trends](https://gml.noaa.gov/ccgg/trends/data.html) — eighteen text
  files, 1.3 MB in all, no key and no registration
- Coverage: **the whole Trends product**: every file linked from the four Trends pages
- Updates: daily, reloaded whole. GML regenerates the Mauna Loa daily and weekly files and the
  global daily curve every day and the rest about monthly, and it restates the last year (now
  and then earlier ones) when a reference gas is recalibrated
- Licence: US government work, freely available. GML asks for fair credit: cite the relevant
  GML record in publications, and consider co-authorship where the data are central
- Citation: Lan, X., Tans, P. and K.W. Thoning: Trends in globally-averaged CO2 determined from
  NOAA Global Monitoring Laboratory measurements. https://doi.org/10.15138/9N0H-ZH07 (and the
  matching pages for CH4, N2O and SF6)

## Tables

| Table | Rows | What it is |
|---|---|---|
| `noaa_gml_monthly` | 2,564 | monthly mean and deseasonalised trend, by `gas` and `site` (`global`, `mlo`) |
| `noaa_gml_annual` | 229 | annual mean and annual growth rate, by `gas` and `site` |
| `noaa_gml_weekly` | 2,738 | Mauna Loa CO2 by week since 1974, with GML's one-year, ten-year and since-1800 comparisons |
| `noaa_gml_daily` | 19,995 | Mauna Loa CO2 by day since 1974, and GML's smoothed global daily curve since 2016 |
| `noaa_gml_files` | 18 | the source files, each with its "File Creation" time and line count |

## The NOAA charts, drawn by ClickHouse

The first three queries redraw the figures on GML's
[global CO2 page](https://gml.noaa.gov/ccgg/trends/global.html) — the server renders the PNG,
text included:

```bash
clickhouse client --database datasets --queries-file noaa_gml/queries/01_recent_global_monthly_mean.sql    > recent.png
clickhouse client --database datasets --queries-file noaa_gml/queries/02_global_monthly_mean_since_1979.sql > global.png
clickhouse client --database datasets --queries-file noaa_gml/queries/03_annual_increase.sql               > increase.png
```

![Recent global monthly mean CO2](images/recent-global-monthly-mean.png)

The last four and a half years: the global monthly mean (red) and the same series with the
seasonal cycle removed (black). The swing of about 4 ppm is the northern hemisphere's forests
breathing in and out; the trend under it climbs by 2-3 ppm a year.

![Global monthly mean CO2 since 1979](images/global-monthly-mean-since-1979.png)

The whole global record. It is not a straight line: it bends upward, because the annual
increase has itself grown.

![Annual global increase of CO2](images/annual-increase.png)

That increase, year by year, with each complete decade's average across it: 0.8 ppm a year in
the 1960s, 1.6 in the 1980s, 2.4 in the 2010s. The tall bars are El Niño years, when a hot, dry
tropics takes up less carbon; 2024 is the record at 3.76.

Each query is the chart as a handful of primitives in pixel coordinates (rectangles, segments,
markers, strings), then a generic rasteriser that turns those into pixels, keeps the topmost
layer at each and ends in `FORMAT PNG`. The text is the public-domain X11 "fixed" 8×16 bitmap
font, embedded as 1,520 bytes of hex. Axis ranges and ticks come from the data, so the charts
follow the dataset as it updates — including the grey date down the right edge, which is the
"File Creation" time of the file GML last published.

## Things that will change your answer

**There are two global averages and they differ.** `noaa_gml_monthly` with `site = 'global'` is
the marine boundary layer average over GML's flask network, the one NOAA reports as "global".
`noaa_gml_daily` with `site = 'global'` is a different estimate — smoothed curves at GML's four
baseline observatories, averaged — and sits a few tenths of a ppm away. Do not join them as if
they were one series.

**The growth rate is not the difference of two annual means.** `growth` is the increase from
1 January to 31 December of the year, as GML computes it; `mean - lag(mean)` gives other
numbers. Before 1980 the global CO2 growth rate is GML's estimate from Mauna Loa and the South
Pole, which is why it exists for 1959-1978 while the global mean does not.

**Mauna Loa is not the globe.** It reads higher, and the gap has grown from about 0.5 ppm in the
1980s to about 1.7 now (`07_mauna_loa_against_the_globe.sql`) — most emissions are in the north,
and air takes a year to cross the equator. And from December 2022 to 4 July 2023 the "Mauna Loa"
numbers come from the Maunakea Observatories, 21 miles north, while lava had the observatory's
road and power cut.

**Some values were never measured.** At Mauna Loa, March 1958 to April 1974 is Scripps
Institution of Oceanography data (C. D. Keeling) with no day counts or standard deviations, and
NOAA interpolates months it is missing. Both carry NULL `ndays`, `sdev` and `average_unc` here —
GML's file marks both with negative numbers and does not distinguish them. The last several
months of the daily and weekly data are preliminary.

**Placeholders are NULL.** GML writes `-9.99`, `-0.99`, `-1` and `-999.99` for "no value" in
columns that cannot be negative; the loader turns all of them into NULL, and the monitor checks
none survives. The one exception kept as published: SF6's growth uncertainty is `0.00` in every
year.

## What is not here

The Trends product is the averaged output. The per-site measurements it is computed from —
flask samples from about fifty sites, the four observatories' hourly in-situ records, aircraft
profiles and tall towers — are separate GML products (the
[data finder](https://gml.noaa.gov/data/data.php?category=Greenhouse%2BGases) and ObsPack), and
are not in this dataset.

## Example queries

See [`queries/`](queries/): the three charts above, the page's headline numbers, the decade
averages, all four gases side by side, Mauna Loa against the globe, and this week's reading.
