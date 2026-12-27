-- drug/label: every field of a label except the metadata is a section, an array of texts. There are about
-- 160 kinds and FDA adds more, so they are rows and not columns. `r` has one column, the JSON of a label.
CREATE TABLE m ENGINE = Memory AS
SELECT s.1 AS section, s.2 AS texts, JSONExtractString(json, 'set_id') AS set_id
FROM r ARRAY JOIN JSONExtractKeysAndValuesRaw(json) AS s
WHERE s.1 NOT IN ('set_id', 'id', 'effective_time', 'version', 'openfda');
SELECT throwIf(count() > 0, 'a section is not an array') FROM m WHERE NOT startsWith(texts, '[') FORMAT Null;
INSERT INTO out_drug_label_sections
SELECT section, set_id, n, text FROM (SELECT section, set_id, JSONExtract(texts, 'Array(String)') AS t FROM m)
ARRAY JOIN t AS text, arrayEnumerate(t) AS n;
INSERT INTO out_drug_labels SELECT {openfda_drug_labels}
FROM (SELECT JSONExtract(json, 'Tuple({structure:openfda_drug_labels})') AS e FROM r);
SELECT throwIf(count() > 0, 'unknown key in an openfda block') FROM r ARRAY JOIN JSONExtractKeys(json, 'openfda') AS k
WHERE k NOT IN (SELECT arrayJoin(tupleNames(openfda)) FROM out_drug_labels) FORMAT Null;
