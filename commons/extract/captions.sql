-- The captions people have written for files: the labels of the mediainfo entity.
SELECT toUInt64OrZero(substring(id, 2)) AS page_id,
       kv.1 AS language,
       JSONExtractString(kv.2, 'value') AS caption
FROM (SELECT id, JSONExtractKeysAndValuesRaw(labels) AS ls
      FROM file('__FILE__', JSONEachRow, 'id String, labels String')
      SETTINGS input_format_json_read_objects_as_strings = 1)
ARRAY JOIN ls AS kv
