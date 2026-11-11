-- Annual means and annual growth rates, global and at Mauna Loa.
--
--     SELECT year, growth FROM datasets.noaa_gml_annual
--     WHERE gas = 'co2' AND site = 'global' ORDER BY year
--
-- Two GML files per series joined on the year: the annual mean (`*_annmean_*`) and the growth
-- rate (`*_gr_*`). They do not cover the same years - the global CO2 growth rate starts in 1959
-- and the global mean in 1979 - so either half can be NULL.
--
-- `growth` is the increase from 1 January to 31 December, not the difference between two annual
-- means; the two give different numbers. Before 1980 the global CO2 growth rate is GML's
-- approximation from Mauna Loa and the South Pole, corrected for their offset from the marine
-- boundary layer (Ballantyne et al., 2012). The last year or two can carry preliminary
-- uncertainties, and GML writes 0.00 for SF6's growth uncertainty throughout; both are kept as
-- published.
ATTACH TABLE datasets.noaa_gml_annual UUID '755cbfe1-7167-5aed-81fe-0ea84c7fdc1f'
(
    gas LowCardinality(String),
    site LowCardinality(String),
    year UInt16,
    mean Nullable(Float64),
    mean_unc Nullable(Float32),
    growth Nullable(Float64),                   -- per year, in `unit`
    growth_unc Nullable(Float32),
    unit LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (gas, site, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
