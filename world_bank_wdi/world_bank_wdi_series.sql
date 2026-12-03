-- What each indicator actually measures.
--
-- 1,498 rows, one per indicator code, and the reason the observation table can be four columns:
-- the unit, the source, the aggregation method and the caveats all belong to the indicator rather
-- than to any one of its nine million observations.
--
-- READ limitations_and_exceptions BEFORE REGRESSING ON SOMETHING. It is where the World Bank says
-- that a series changed definition in 1991, or that half the countries model it rather than
-- measure it, or that it is not comparable across countries at all. It is populated for most of
-- the indicators people reach for first.
--
--     SELECT indicator_name, unit_of_measure, periodicity, source
--     FROM datasets.world_bank_wdi_series WHERE indicator_code = 'NY.GDP.PCAP.KD'
--
-- The license is per indicator, which is why it is a column. WDI as a whole is CC BY 4.0 and
-- 1,489 of these say so, three are CC BY 3.0 IGO, and six carry "SIPRI terms and conditions" -
-- the military expenditure and arms transfer series. SIPRI's terms do not grant redistribution,
-- so those six are described here and their observations are not loaded; see world_bank_wdi.sql.
-- Keeping the rows means the absence is visible and explained rather than looking like a gap.
ATTACH TABLE datasets.world_bank_wdi_series UUID '2dd426a9-0ec7-5a10-a273-4bc869919cb1'
(
    indicator_code LowCardinality(String),      -- 'NY.GDP.PCAP.CD'; joins world_bank_wdi
    topic LowCardinality(String),               -- 'Economic Policy & Debt: National accounts: ...'
    indicator_name String,                      -- usually carries the unit in brackets
    short_definition String,
    long_definition String,
    unit_of_measure LowCardinality(String),     -- often empty; the name is the practical source
    periodicity LowCardinality(String),         -- 'Annual' for nearly all of it
    base_period String,
    other_notes String,
    aggregation_method LowCardinality(String),  -- how the World Bank builds the regional totals
    limitations_and_exceptions String,          -- read this one
    notes_from_original_source String,
    general_comments String,
    source String,                              -- the upstream agency, which is rarely the Bank
    statistical_concept_and_methodology String,
    development_relevance String,
    related_source_links String,
    other_web_links String,
    related_indicators String,
    -- 'CC BY-4.0' for all but nine. The six 'SIPRI terms and conditions' rows have no
    -- observations in world_bank_wdi; the monitor asserts that.
    license_type LowCardinality(String)
)
ENGINE = MergeTree
-- No PARTITION BY. 1,498 rows.
ORDER BY indicator_code
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
