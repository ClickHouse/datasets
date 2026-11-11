-- One BLS data file -> rows of bls_observations.
--
-- The file is tab-separated with a header, CRLF line endings, and every field padded with spaces
-- to a fixed width - a 1980s fixed-format layout wearing tabs. `input_format_tsv_crlf_end_of_line`
-- deals with the first, skipping one line with the second, and trim() with the third.
--
-- The column list is substituted in rather than assumed, because two of the sixty-six surveys do
-- not have five columns. The collective bargaining files (`bg`, `bp`, last published in 1996)
-- carry seven: series_id, year, period, value, cont_break, status, footnote_exists. Reading them
-- positionally puts `cont_break` - which is 'N' or 'Y' - into the footnote column, quietly, on
-- every row. So the loader reads the header and names the columns, and anything beyond the five
-- this table has is dropped on purpose.
--
-- Every source column is read as a String and prefixed `c_`. An output alias that repeats the
-- name of the column it is computed from shadows that column for the rest of the query, so
-- `trim(both ' ' FROM period) AS period` is a cyclic definition rather than a cleanup.
--
-- The value column is where the care goes. '-' means the figure is missing - suppressed for
-- confidentiality in the injury and wage surveys, not collected, or not applicable - and it has
-- to become NULL rather than 0. `toFloat64OrNull` would do that on its own, but naming the case
-- is the point: a future reader who sees `toFloat64OrZero` here will not know what it cost.
--
-- And one survey writes money as money. Every value in the National Compensation Survey's data
-- file is '$15.09' rather than '15.09', so without the dollar sign coming off, all 368,675 of
-- its rows parse as NULL and the survey appears to be entirely suppressed. A scan of the value
-- column of all 825 data files found this and nothing else: '-', numbers, and nc's dollars.
--
-- The date is NULL for the aggregate periods and set for the real ones, which is what lets a
-- query say "observations, not annual averages" in three words. See bls_observations.sql.
SELECT
    '__SURVEY__' AS survey,
    series_id,
    year,
    period,
    multiIf(
        period IN ('M13', 'Q05', 'S03'), CAST(NULL, 'Nullable(Date32)'),
        period LIKE 'M%', toNullable(makeDate32(year, toUInt8OrZero(substring(period, 2, 2)), 1)),
        period LIKE 'Q%', toNullable(makeDate32(year, (toUInt8OrZero(substring(period, 2, 2)) - 1) * 3 + 1, 1)),
        period = 'S01', toNullable(makeDate32(year, 1, 1)),
        period = 'S02', toNullable(makeDate32(year, 7, 1)),
        period = 'A01', toNullable(makeDate32(year, 1, 1)),
        CAST(NULL, 'Nullable(Date32)')) AS date,
    value,
    footnotes
FROM (
    SELECT
        trim(both ' ' FROM c_series_id) AS series_id,
        toUInt16OrZero(trim(both ' ' FROM c_year)) AS year,
        trim(both ' ' FROM c_period) AS period,
        if(trim(both ' ' FROM c_value) = '-', NULL,
           toFloat64OrNull(replaceAll(trim(both ' ' FROM c_value), '$', ''))) AS value,
        __FOOTNOTE__ AS footnotes
    FROM file('__FILE__', TSV, '__STRUCT__')
    -- A few files end a row after the footnote column's tab, and a few of the oldest end it before.
    SETTINGS input_format_tsv_skip_first_lines = 1,
             input_format_tsv_crlf_end_of_line = 1,
             input_format_tsv_allow_variable_number_of_columns = 1
)
WHERE series_id != '' AND year > 1800
