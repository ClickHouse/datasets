-- One row per entity, with the English label and description denormalised in.
--
-- The counts are the cheap way to ask "how big is this item" without touching the other tables,
-- and `label`/`description` save the join that nine queries in ten would otherwise start with.
--
-- `label` falls back to `mul`, and without that it is wrong for Q42. Wikidata added the `mul`
-- language code in 2024 for labels that are the same in every language - a person's name, a
-- chemical formula, a catalogue number - and moved them out of the per-language entries. 20.8
-- million entities now carry a `mul` label, 10.7 million of them have no `en` label at all,
-- and Douglas Adams is one of them: `labels.en` does not exist and `labels.mul` is
-- "Douglas Adams". Reading only `en` leaves a quarter of the project with a blank name.
--
-- The inner SELECT renames the JSON columns to `lj`, `dj`, `aj`, `cj`, `sj` and that is not
-- cosmetic. The output columns are called `labels`, `descriptions`, `aliases` and `sitelinks`,
-- which are also the names of the JSON objects they are counted from, and an alias shadows the
-- column it is computed from for the whole SELECT - so `JSONExtractString(labels, 'en', 'value')`
-- would be handed the UInt16 count and fail with "illegal type: UInt16". The structure passed to
-- `file()` has to keep the JSON's own key names, so the renaming has to happen a level down.
SELECT id, type, datatype, label, description,
       labels, descriptions, aliases, statements, sitelinks, lastrevid, modified
FROM (
    SELECT
        id,
        type,
        datatype,
        if(JSONHas(lj, 'en'), JSONExtractString(lj, 'en', 'value'),
                              JSONExtractString(lj, 'mul', 'value'))      AS label,
        JSONExtractString(dj, 'en', 'value')                      AS description,
        toUInt16(length(JSONExtractKeys(lj)))                     AS labels,
        toUInt16(length(JSONExtractKeys(dj)))                     AS descriptions,
        toUInt16(arraySum(arrayMap(k -> JSONLength(aj, k), JSONExtractKeys(aj)))) AS aliases,
        toUInt32(arraySum(arrayMap(k -> JSONLength(cj, k), JSONExtractKeys(cj)))) AS statements,
        toUInt16(length(JSONExtractKeys(sj)))                     AS sitelinks,
        lastrevid,
        parseDateTimeBestEffortOrZero(modified)                   AS modified
    FROM (
        SELECT id, type, datatype, lastrevid, modified,
               labels AS lj, descriptions AS dj, aliases AS aj, claims AS cj, sitelinks AS sj
        FROM file('__FILE__', JSONEachRow,
             'id String, type String, datatype String, labels String, descriptions String,
              aliases String, claims String, sitelinks String, lastrevid UInt64, modified String')
        SETTINGS input_format_json_read_objects_as_strings = 1
    )
)
