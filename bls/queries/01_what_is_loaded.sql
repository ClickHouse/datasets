-- What the sixty-six surveys are and how much of each is here.
--
-- Start here. "BLS" is not one dataset: `cu` and `cw` are the same price index computed for two
-- populations, `ce` and `ee` are the same payroll survey either side of a redesign, and six
-- separate directories publish the occupational injury characteristics under six vintages of the
-- case-coding manual. The row counts make the shape obvious - four injury surveys are two thirds
-- of the observations and nobody has ever asked them a question.
-- `obs`, not `observations`: an output alias that repeats the name of the column it is computed
-- from shadows that column for the rest of the query, so ORDER BY would sort the formatted
-- strings and put "95.62 thousand" above "9.94 million".
SELECT
    survey,
    title,
    formatReadableQuantity(observations) AS obs,
    formatReadableQuantity(series) AS ser,
    concat(toString(first_year), '-', toString(last_year)) AS span,
    formatReadableSize(bytes) AS source_size
FROM bls_surveys FINAL
ORDER BY observations DESC;
