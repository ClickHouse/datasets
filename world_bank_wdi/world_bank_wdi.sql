-- World Development Indicators: the World Bank's cross-country macro panel.
--
-- ~1,500 indicators for 265 economies from 1960 to the present - GDP, population, trade, health,
-- education, energy, governance - assembled by the World Bank from national accounts, UN agencies
-- and its own surveys. It is the dataset almost every cross-country growth or development
-- regression starts from, and the one most often got wrong in the two ways described below.
--
--     -- GDP per capita growth, five largest economies, since 2000.
--     SELECT year, country_code, round(value) AS gdp_pc_usd
--     FROM datasets.world_bank_wdi
--     WHERE indicator_code = 'NY.GDP.PCAP.CD'
--       AND country_code IN ('USA', 'CHN', 'JPN', 'DEU', 'IND') AND year >= 2000
--     ORDER BY year, country_code
--
-- Forty-eight of the 265 "countries" are aggregates. 'WLD' is the world, 'EUU' the European
-- Union, 'LIC' all low-income countries, and they sit in this table beside Belgium and Chad with
-- nothing in the observation row to tell them apart. Summing a value across every country_code
-- therefore counts most of the planet several times over - once as itself, once for its region,
-- once for its income group, once for the world. The distinction lives in
-- world_bank_wdi_countries.is_aggregate, and every query that aggregates across economies has to
-- join it:
--
--     SELECT sum(value) FROM datasets.world_bank_wdi AS w
--     INNER JOIN datasets.world_bank_wdi_countries AS c USING (country_code)
--     WHERE w.indicator_code = 'SP.POP.TOTL' AND w.year = 2023 AND NOT c.is_aggregate
--
-- Absence is not zero, and it is the common case. The source is a 398,468 x 66 grid of which 34%
-- is populated; the empty 66% is "not collected, not reported, or not applicable", which is not a
-- value and is not stored. A country missing from a year did not report zero. Interpolating
-- across a gap is a modelling decision, and the gaps are frequent enough that making it by
-- accident - a LEFT JOIN against a year range, a fillna(0) - changes results.
--
-- Six indicators are deliberately absent. WDI is CC BY 4.0 except where a third party's terms
-- apply: the SIPRI military expenditure and arms transfer series (MS.MIL.XPND.*, MS.MIL.MPRT.KD,
-- MS.MIL.XPRT.KD) carry SIPRI's own licence, which does not grant redistribution. They are
-- described in world_bank_wdi_series, so you can see what exists and go to SIPRI for it, but no
-- observation of them is loaded here and the monitor asserts that stays true.
ATTACH TABLE datasets.world_bank_wdi UUID '974678f9-dc24-5245-805a-337754bc7319'
(
    -- The World Bank's three-letter economy code: ISO 3166-1 alpha-3 for countries, and its own
    -- codes for the aggregates ('WLD', 'EUU', 'OED'). Joins world_bank_wdi_countries.
    indicator_code LowCardinality(String),      -- joins world_bank_wdi_series.indicator_code
    country_code LowCardinality(String),
    year UInt16,                                -- the observation year; the file starts at 1960
    -- Float64 throughout. The source mixes counts, ratios, percentages and current-dollar levels
    -- in one column, spanning 1e-4 to 1e14, and the unit is a property of the indicator rather
    -- than of the row - see world_bank_wdi_series.unit_of_measure and the indicator name, which
    -- usually carries it in brackets.
    value Float64
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
-- Indicator first: a question here is almost always about one indicator ("GDP per capita, these
-- countries, these years"), and one indicator is 1/1500th of the table. Country before year
-- because a country's own series through time is the next most common read.
ORDER BY (indicator_code, country_code, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
