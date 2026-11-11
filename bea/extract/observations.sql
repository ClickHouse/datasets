-- One NipaData<freq>.txt -> rows of bea_observations.
--
-- The file is CSV with a header whose first column name begins with a `%`, and the values are
-- quoted with thousands separators: "105,322" rather than 105322. ClickHouse's CSV reader takes
-- the quotes off and leaves the commas, so `toFloat64OrNull` on the field as it stands returns
-- NULL for every value above a thousand - that is, for most of the national accounts - and the
-- table looks correct wherever the economy was small.
--
-- Nothing else in 3.55 million rows needs cleaning; once the separators are gone every value
-- parses, so this column is not Nullable and does not need to be.
--
-- The period is BEA's own string and the date is derived from it: '1929' is a year, '1947Q1' a
-- quarter, '1967M01' a month, and the date is the first day of the span.
SELECT
    series,
    '__FREQ__' AS freq,
    period,
    multiIf(
        length(period) = 4, makeDate32(toUInt16(period), 1, 1),
        substring(period, 5, 1) = 'Q',
            makeDate32(toUInt16(substring(period, 1, 4)),
                       (toUInt8(substring(period, 6, 2)) - 1) * 3 + 1, 1),
        substring(period, 5, 1) = 'M',
            makeDate32(toUInt16(substring(period, 1, 4)), toUInt8(substring(period, 6, 2)), 1),
        makeDate32(toUInt16OrZero(substring(period, 1, 4)), 1, 1)) AS date,
    toFloat64(replaceAll(raw_value, ',', '')) AS value
FROM (
    SELECT trim(both ' ' FROM c1) AS series,
           trim(both ' ' FROM c2) AS period,
           trim(both ' ' FROM c3) AS raw_value
    FROM file('__FILE__', CSV, 'c1 String, c2 String, c3 String')
    SETTINGS input_format_csv_skip_first_lines = 1
)
WHERE series != '' AND period != ''
