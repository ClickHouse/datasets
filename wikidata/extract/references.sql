-- Where each statement says it came from. `block` numbers the reference blocks of a statement:
-- one block is one source, and its snaks are the fields of that citation - stated in, reference
-- URL, retrieved, title, publication date.
SELECT entity, statement, block, property, datatype, snaktype, value_type, value,
       amount, unit, lower_bound, upper_bound, time_precision, calendar,
       latitude, longitude, coord_precision, globe, language
FROM (
    SELECT
        entity, statement, block,
        JSONExtractString(snak, 'property') AS property,
-- The value projection, shared by the three snak tables.
--
-- A *snak* is Wikidata's name for one property-value assertion: `{snaktype, property, datavalue:
-- {value, type}, datatype}`. The same shape appears as a statement's main value, as a qualifier
-- and inside a reference, so claims.sql, qualifiers.sql and references.sql all include this file
-- and all three end up with the same twelve value columns meaning the same thing.
--
-- The caller must have an alias named `snak` holding the snak JSON.
--
-- `value` is the one column to reach for: the canonical text of the value whatever its type - a
-- Q-id for an entity, the string for a string, the amount for a quantity, the time for a time.
-- `WHERE property = 'P31' AND value = 'Q5'` is "is a human" and needs nothing else.
--
-- `extract(u, '[QPL][0-9]+$')` turns Wikidata's URI form of an entity reference into the bare id:
-- units, calendar models and globes arrive as `http://www.wikidata.org/entity/Q712226`, and a
-- dimensionless quantity arrives as the string `1`, which the pattern correctly reduces to ''.
__VALUE__
    FROM (
        SELECT entity, statement, block,
               arrayJoin(arrayFlatten(arrayMap(k -> JSONExtractArrayRaw(snaks, k),
                                               JSONExtractKeys(snaks)))) AS snak
        FROM (
            SELECT entity, statement, toUInt8(b) AS block,
                   JSONExtractRaw(refblock, 'snaks') AS snaks
            FROM (
                SELECT entity, toUInt16(n) AS statement,
                       JSONExtractArrayRaw(ps.2, 'references') AS refs
                FROM (
                    SELECT id AS entity, arrayFlatten(arrayMap(p -> arrayMap(s -> (p, s), JSONExtractArrayRaw(claims, p)), JSONExtractKeys(claims))) AS sts
                    FROM file('__FILE__', JSONEachRow, 'id String, claims String')
                    SETTINGS input_format_json_read_objects_as_strings = 1
                ) ARRAY JOIN sts AS ps, arrayEnumerate(sts) AS n
            ) ARRAY JOIN refs AS refblock, arrayEnumerate(refs) AS b
        ) WHERE snaks != ''
    )
)
