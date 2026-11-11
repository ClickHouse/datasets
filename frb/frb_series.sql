-- One row per series: what it is called, how often it is published, and in what unit.
--
--     SELECT series, short_name, long_name FROM datasets.frb_series
--     WHERE release = 'H15' AND long_name ILIKE '%10-year%'
--
-- `long_name` is the only readable text in this dataset and it is worth searching before
-- anything else. The series names are mnemonics - RIFSPFF_N.B, FA386000105.Q, SUBLPDCIAI_N.Q -
-- and are not guessable.
--
-- `attrs` is what the mnemonic decodes to, and the keys differ by release because the releases
-- are about different things: H.15 has instrument and maturity, Z.1 has sector, instrument,
-- type and prefix, the senior loan officer survey has bank size, loan type and panel. Each value
-- resolves in frb_codes under the matching code list - 'INSTRUMENT' against 'CL_INST',
-- 'MATURITY' against 'CL_MATURITY' - and the release has to be part of that join.
ATTACH TABLE datasets.frb_series UUID '18f411d6-36b8-5140-9f76-ca1c6d97862c'
(
    release LowCardinality(String),
    series String,                              -- joins frb_observations
    short_name String,                          -- 'Federal funds'
    long_name String,                           -- 'Federal funds effective rate'
    -- A code, not a word: 9 is business-daily, 8 daily, 19 weekly, 129 monthly, 162 quarterly.
    -- Resolves in frb_codes under 'CL_FREQ'. The same quantity is usually published at several
    -- frequencies as separate series, distinguished by the suffix of the name.
    freq LowCardinality(String),
    -- The Board's own spelling, underscores and all: 'Percent:_Per_Year', 'Index:_2017_100',
    -- 'Currency'. Left as published rather than tidied, so it matches the source and its code
    -- list; 'CL_UNIT' in frb_codes has the same strings.
    unit LowCardinality(String),
    -- The power of ten the values are in. '1000000' on a Z.1 series means the numbers are
    -- millions of dollars, and multiplying by it is how to get dollars.
    unit_mult LowCardinality(String),
    attrs Map(LowCardinality(String), String)
)
ENGINE = MergeTree
ORDER BY (release, series)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
