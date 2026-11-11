-- How to find anything: search `long_name`, then read `attrs`.
--
-- The series names are mnemonics and are not guessable - RIFLGFCY10_N.B is the ten-year
-- Treasury, FA152090005.Q is household net worth, RXI$US_N.B.EU is the euro. The long name is
-- the only readable text in the dataset, and `attrs` is what the mnemonic decodes to once you
-- have found one.
--
-- The same quantity is usually published at several frequencies as separate series - look at the
-- suffix after the last dot - so a search returns the daily, monthly and annual versions of the
-- same thing side by side.
SELECT
    release,
    series,
    long_name,
    freq,
    unit,
    attrs
FROM frb_series
WHERE long_name ILIKE '%constant maturity%' AND long_name ILIKE '%10-year%'
ORDER BY release, series;
