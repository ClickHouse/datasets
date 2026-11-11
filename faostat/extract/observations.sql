-- One FAOSTAT "normalized" CSV -> rows of faostat_observations.
--
-- The columns differ by domain: most have Area, Item, Element, Year, Unit, Value and Flag, the
-- trade matrices have Reporter and Partner Countries instead of Area, the survey domains have
-- Survey and Indicator and no Year at all. Only Element, Unit, Value and Flag are in all 69.
--
-- So the file is read positionally - `c1` to `cN`, all String - and the header is zipped against
-- those columns into a map, from which the common dimensions are pulled by name and the rest is
-- kept as it was called. Both substitutions are small: the names, and the list `[c1, ..., cN]`.
--
-- A proper CSV reader rather than splitting on commas, because the labels contain them:
-- "Almonds, in shell" is one field.
SELECT
    '__DATASET__' AS dataset,
    m['Area Code'] AS area_code,
    m['Area'] AS area,
    m['Item Code'] AS item_code,
    m['Item'] AS item,
    m['Element Code'] AS element_code,
    m['Element'] AS element,
    toUInt16OrZero(m['Year']) AS year,
    m['Unit'] AS unit,
    toFloat64OrNull(m['Value']) AS value,
    m['Flag'] AS flag,
    m['Note'] AS note,
    mapFilter((k, v) -> (k NOT IN ('Area Code', 'Area', 'Item Code', 'Item', 'Element Code',
                                   'Element', 'Year', 'Year Code', 'Unit', 'Value', 'Flag',
                                   'Note')) AND v != '', m) AS dims
FROM (
    SELECT CAST(arrayMap(i -> (hdr[i], vals[i]),
                         range(1, least(length(hdr), length(vals)) + 1)), 'Map(String, String)') AS m
    FROM (
        SELECT __HEADER__ AS hdr, __COLS__ AS vals
        FROM file('__FILE__', CSV, '__STRUCT__')
        SETTINGS input_format_csv_skip_first_lines = 1,
                 input_format_csv_allow_variable_number_of_columns = 1
    )
)
