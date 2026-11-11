-- convert.py's series TSV -> rows of frb_series.
--
-- The only work is the attributes, which arrive as a JSON object because their keys differ by
-- release - instrument and maturity for the interest rates, sector and instrument and prefix for
-- the financial accounts, bank size and loan type for the loan officer survey - and there is no
-- common set to make columns from.
--
-- JSON rather than a ClickHouse map literal written by Python, on purpose. A literal has to be
-- escaped exactly once, for the literal and not for the TSV around it, and getting that wrong
-- produces "Cannot read map from text" on whichever row first contains a quote. JSON has one
-- escaping and JSONExtract applies the matching one.
SELECT
    release,
    series,
    short_name,
    long_name,
    freq,
    unit,
    unit_mult,
    JSONExtract(attrs, 'Map(String, String)') AS attrs
FROM file('__FILE__', TSV,
     'release String, series String, short_name String, long_name String,
      freq String, unit String, unit_mult String, attrs String')
