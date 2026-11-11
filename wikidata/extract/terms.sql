-- Labels, descriptions and aliases in one table, told apart by `kind`.
--
-- They are three different objects in the dump with the same shape, except that aliases are an
-- array per language rather than a single value - hence the extra arrayJoin on that branch.
SELECT entity, 'label' AS kind, kv.1 AS language, JSONExtractString(kv.2, 'value') AS value
FROM (SELECT id AS entity, JSONExtractKeysAndValuesRaw(labels) AS ls
      FROM file('__FILE__', JSONEachRow, 'id String, labels String')
      SETTINGS input_format_json_read_objects_as_strings = 1)
ARRAY JOIN ls AS kv
UNION ALL
SELECT entity, 'description', kv.1, JSONExtractString(kv.2, 'value')
FROM (SELECT id AS entity, JSONExtractKeysAndValuesRaw(descriptions) AS ds
      FROM file('__FILE__', JSONEachRow, 'id String, descriptions String')
      SETTINGS input_format_json_read_objects_as_strings = 1)
ARRAY JOIN ds AS kv
UNION ALL
SELECT entity, 'alias', lang, JSONExtractString(a, 'value')
FROM (SELECT entity, kv.1 AS lang, arrayJoin(JSONExtractArrayRaw(kv.2)) AS a
      FROM (SELECT id AS entity, JSONExtractKeysAndValuesRaw(aliases) AS als
            FROM file('__FILE__', JSONEachRow, 'id String, aliases String')
            SETTINGS input_format_json_read_objects_as_strings = 1)
      ARRAY JOIN als AS kv)
