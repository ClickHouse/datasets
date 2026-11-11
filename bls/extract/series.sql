-- One BLS series file -> rows of bls_series.
--
-- Every survey codes its series identifier out of its own dimensions and so publishes its own set
-- of columns: four for average prices, thirteen for JOLTS, thirty-eight for the household survey,
-- and no two agree on the order. Only `series_id` is in the same place in all of them.
--
-- So the header is read by the loader and substituted in as an array literal, the line is split on
-- tabs, and the two are zipped into a map. The named columns are pulled out of that map by name
-- and whatever is left stays in `attrs`. Nothing here depends on a column's position, which is
-- what makes one query work for sixty-six files.
--
-- The header line is dropped by matching it rather than by skipping a line, because LineAsString
-- has no skip setting: no series is called 'series_id'.
SELECT
    '__SURVEY__' AS survey,
    m['series_id'] AS series_id,
    m['series_title'] AS title,
    -- Filled in by the second pass in lib.sh, which has bls_codes to look the codes up in; it is
    -- here as a column so the staging table's shape is stated rather than relied on. A Native
    -- insert matches columns by name and silently defaults the ones it is not given.
    '' AS label,
    toUInt16OrZero(m['begin_year']) AS begin_year,
    m['begin_period'] AS begin_period,
    toUInt16OrZero(m['end_year']) AS end_year,
    m['end_period'] AS end_period,
    m['footnote_codes'] AS footnotes,
    mapFilter((k, v) -> (k NOT IN ('series_id', 'series_title', 'begin_year', 'begin_period',
                                   'end_year', 'end_period', 'footnote_codes')) AND v != '', m) AS attrs
FROM (
    SELECT CAST(arrayMap(i -> (hdr[i], f[i]),
                         range(1, least(length(hdr), length(f)) + 1)), 'Map(String, String)') AS m
    FROM (
        SELECT __HEADER__ AS hdr,
               arrayMap(x -> trim(both ' ' FROM x),
                        splitByChar('\t', replaceAll(line, '\r', ''))) AS f
        FROM file('__FILE__', LineAsString)
        WHERE length(line) > 1 AND f[1] != 'series_id'
    )
)
WHERE series_id != ''
