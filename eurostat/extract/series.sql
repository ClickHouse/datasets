-- One Eurostat dataset's TSV -> rows of eurostat_series.
--
-- Only the first column of each line is needed: the dimension values, comma-separated in the
-- order the dataset declares them. The names are everything before the `\TIME_PERIOD` in the
-- header's first cell, read here by a scalar subquery rather than substituted in by the loader -
-- see extract/observations.sql for why.
--
-- Lower-cased, because the header spells them in lower case and the code lists are keyed that
-- way; the dataset codes themselves are upper case.
WITH (
    SELECT arrayMap(x -> lower(trim(both ' ' FROM x)),
                    splitByChar(',', replaceOne(splitByChar('\t', line)[1], '\\TIME_PERIOD', '')))
    FROM file('__FILE__', LineAsString)
    WHERE position(line, '\\TIME_PERIOD') > 0
    -- `dimnames`, not `dims`: the output column is called `dims` and an alias shadows the
    -- name it is computed from for the whole query.
    LIMIT 1) AS dimnames
SELECT
    '__DATASET__' AS dataset,
    series,
    CAST(arrayMap(i -> (dimnames[i], parts[i]),
                  range(1, least(length(dimnames), length(parts)) + 1)), 'Map(String, String)') AS dims
FROM (
    SELECT f[1] AS series,
           splitByChar(',', f[1]) AS parts
    FROM (
        SELECT splitByChar('\t', replaceAll(line, '\r', '')) AS f
        FROM file('__FILE__', LineAsString)
        WHERE length(line) > 1 AND position(f[1], '\\TIME_PERIOD') = 0
    )
)
WHERE series != ''
