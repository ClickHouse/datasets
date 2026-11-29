-- USGS historical statistics for mineral and material commodities: a century of US supply and
-- demand for about ninety commodities (Data Series 140), and world production by country since
-- 1990 for six (Data Series 896). One row per number.
--
--   ds140   "Historical Statistics for Mineral and Material Commodities in the United States":
--           one workbook per commodity, a row per year from 1900 (or when records begin) and a
--           column per statistic - production, imports, exports, stocks, apparent consumption,
--           unit value in current and in constant 1998 dollars, and world production. `country`
--           is empty: these are United States figures, except the columns whose statistic says
--           World.
--   ds896   "Historical Global Statistics": aluminum (bauxite, alumina, primary metal), cadmium,
--           copper (mine, refinery), iron and steel, lead, salt - every producing country, 1990
--           onwards. `country` is the country, including the source's own Total rows.
--
-- **Units.** `unit` is what the column header states, when it states one ($/t, 98$/t, gross
-- weight). When it is empty the number is in the workbook's general unit, which is in
-- `units_note` - almost always metric tons, of contained metal or gross weight as it says.
-- Read both before adding numbers from different commodities.
--
-- **The symbols.** A cell the USGS filled with a symbol rather than a number keeps the symbol in
-- `value_text` and has `value` NULL: NA not available, W withheld to avoid disclosing company
-- data, XX not applicable, E estimated. The one exception is DS896's "--", which every legend
-- defines as zero, and which is therefore 0 here with '--' in `value_text`.
--
-- The Mineral Commodity Summaries data releases (the yearly world production and reserves by
-- country) are not here: they are published only on ScienceBase, which answers automated clients
-- with a Cloudflare challenge. See the README.
--
-- Public domain (works of the United States government).
ATTACH TABLE datasets.usgs_minerals_series UUID '6b546d89-e052-5717-9a73-36cab5352671'
(
    series LowCardinality(String) COMMENT 'ds140 (US historical statistics) or ds896 (world production by country)',
    commodity LowCardinality(String) COMMENT 'The commodity as the workbook''s title names it: Copper, Iron ore, Rare earths, Sand and gravel (construction). A workbook with several tables (clays, wood, titanium minerals) has a name per table',
    file LowCardinality(String) COMMENT 'The workbook it came from, without .xlsx: ds140-copper-2020. The year in the name is the USGS''s revision, not the period covered',
    sheet LowCardinality(String) COMMENT 'The worksheet',
    country LowCardinality(String) COMMENT 'ds896: the country, or the source''s Total row. ds140: empty (United States figures)',
    statistic LowCardinality(String) COMMENT 'What the number is, from the column header with its unit and footnote marks removed: Primary production, Imports, Apparent consumption, Unit value, World production. For ds896, the type of production (Mine: Concentrates, Refinery: Primary total) or the sheet name',
    unit LowCardinality(String) COMMENT 'Unit stated in the header ($/t, 98$/t - constant 1998 dollars - gross weight, metal content); empty when the workbook''s general unit applies',
    units_note LowCardinality(String) COMMENT 'The workbook''s general unit, verbatim: ''All values are in metric tons (t) copper content unless otherwise noted''',
    header String COMMENT 'The column header (ds140) or row label (ds896) verbatim, footnote marks and all',
    year UInt16,
    value Nullable(Float64) COMMENT 'The number; NULL where the cell holds a symbol (see value_text). ds896''s -- (zero) is 0',
    value_text LowCardinality(String) COMMENT 'What the cell said when it was not a plain number: NA, W, XX, E, --, < 100,000. Empty for a number'
)
ENGINE = MergeTree
ORDER BY (series, commodity, statistic, country, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
