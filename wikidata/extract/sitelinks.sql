-- Which page on which wiki this entity is about: the join between Wikidata and every other
-- Wikimedia project, and the reason an interlanguage link works.
SELECT entity, kv.1 AS site,
       JSONExtractString(kv.2, 'title') AS title,
       JSONExtract(kv.2, 'badges', 'Array(String)') AS badges
FROM (SELECT id AS entity, JSONExtractKeysAndValuesRaw(sitelinks) AS sl
      FROM file('__FILE__', JSONEachRow, 'id String, sitelinks String')
      SETTINGS input_format_json_read_objects_as_strings = 1)
ARRAY JOIN sl AS kv
