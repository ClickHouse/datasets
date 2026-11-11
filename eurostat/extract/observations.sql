-- One Eurostat dataset's TSV -> rows of eurostat_observations.
--
-- The file is a dense matrix: the first column is the row's dimension values joined with commas,
-- every other column is a period, and the header names them. So the unpivot is done here, in
-- ClickHouse rather than in a script, and ARRAY JOIN turns one line into one row per period.
--
-- The period labels come from the file's own header, read by a scalar subquery, rather than
-- being substituted in as a literal by the loader. ERT_BIL_EUR_D is daily exchange rates since
-- 1974 and has 13,950 period columns; an array literal of 13,950 strings is 180 KB of query
-- text, and sed quietly produced nothing at all for it - which arrived as
-- "Unknown expression identifier FORMAT", because the empty query left `FORMAT Native` to be
-- parsed as a SELECT. Reading the header here has no such limit, and `LIMIT 1` on the first line
-- of the file costs nothing.
--
-- A cell is a value and then a flag, separated by a space: '18336 u', '3422.5 ', ': c', ': '.
-- ':' is Eurostat's "not available". A cell with neither a value nor a flag says nothing and is
-- dropped - most cells of most datasets are exactly that, and keeping them would multiply the
-- table by an order of magnitude to record an absence. ':' with a flag is kept, because 'c' for
-- confidential is a statement about the world rather than a gap in the file.
--
-- The period shape decides the frequency, not the dataset: AVIA_PAOC publishes annual, quarterly
-- and monthly columns side by side, so '1993', '1993-Q1' and '1993-01' are three different
-- observations that all begin on 1 January 1993.
WITH (
    SELECT arrayMap(x -> trim(both ' ' FROM x),
                    arraySlice(splitByChar('\t', replaceAll(line, '\r', '')), 2))
    FROM file('__FILE__', LineAsString)
    WHERE position(line, '\\TIME_PERIOD') > 0
    LIMIT 1) AS periods
SELECT
    '__DATASET__' AS dataset,
    series,
    period,
    period_type,
    date,
    value,
    flags
FROM (
    SELECT
        f[1] AS series,
        periods[idx] AS period,
        multiIf(length(period) = 4, 'A',
                substring(period, 6, 1) = 'Q', 'Q',
                substring(period, 6, 1) = 'S', 'S',
                substring(period, 6, 1) = 'W', 'W',
                length(period) = 7, 'M',
                length(period) = 10, 'D',
                '?') AS period_type,
        multiIf(
            period_type = 'A', makeDate32(toUInt16OrZero(substring(period, 1, 4)), 1, 1),
            period_type = 'Q', makeDate32(toUInt16OrZero(substring(period, 1, 4)),
                                          (toUInt8OrZero(substring(period, 7, 1)) - 1) * 3 + 1, 1),
            period_type = 'S', makeDate32(toUInt16OrZero(substring(period, 1, 4)),
                                          (toUInt8OrZero(substring(period, 7, 1)) - 1) * 6 + 1, 1),
            period_type = 'M', makeDate32(toUInt16OrZero(substring(period, 1, 4)),
                                          toUInt8OrZero(substring(period, 6, 2)), 1),
            period_type = 'D', toDate32OrDefault(period, makeDate32(1900, 1, 1)),
            -- A week: the Monday of ISO week n, reached from 4 January, which is always in
            -- week 1 whatever the year.
            period_type = 'W', toDate32(toStartOfWeek(
                makeDate32(toUInt16OrZero(substring(period, 1, 4)), 1, 4)
                    + INTERVAL (toUInt8OrZero(substring(period, 7, 2)) - 1) WEEK, 1)),
            makeDate32(1900, 1, 1)) AS date,
        trim(both ' ' FROM f[idx + 1]) AS cell,
        trim(both ' ' FROM splitByChar(' ', cell)[1]) AS raw_value,
        trim(both ' ' FROM arrayStringConcat(arraySlice(splitByChar(' ', cell), 2), '')) AS flags,
        if(raw_value = ':' OR raw_value = '', NULL, toFloat64OrNull(raw_value)) AS value
    FROM (
        SELECT splitByChar('\t', replaceAll(line, '\r', '')) AS f
        FROM file('__FILE__', LineAsString)
        WHERE length(line) > 1 AND position(f[1], '\\TIME_PERIOD') = 0
    )
    ARRAY JOIN range(1, length(periods) + 1) AS idx
    WHERE length(f) > idx
)
WHERE series != '' AND (value IS NOT NULL OR flags != '')
