-- One row per named entity per post.
--
-- **17% of posts spell the key `entitites`, with three t's.** It is a typo in the published
-- dataset, it is consistent - a post has one spelling or the other and never both - and a
-- loader that reads only `entities` silently drops a sixth of the entities in the corpus
-- without failing or warning. That is the whole reason for the `if(JSONHas(...))` below.
--
-- `entity_text` is documented as "string or integer", so a numeric span would come back empty
-- from JSONExtractString; the fallback takes the raw token and strips its quotes.
SELECT label, text, no, thread, time, start, end
FROM (
    SELECT
        no, thread, time,
        JSONExtractString(e, 'entity_label') AS label,
        if(JSONExtractString(e, 'entity_text') != '',
           JSONExtractString(e, 'entity_text'),
           replaceAll(JSONExtractRaw(e, 'entity_text'), '"', '')) AS text,
        toUInt32(JSONExtractUInt(e, 'entity_start')) AS start,
        toUInt32(JSONExtractUInt(e, 'entity_end')) AS end
    FROM (
        SELECT
            JSONExtractUInt(p, 'no') AS no,
            if(JSONExtractUInt(p, 'resto') = 0, no, JSONExtractUInt(p, 'resto')) AS thread,
            toDateTime(JSONExtractUInt(p, 'time'), 'UTC') AS time,
            arrayJoin(JSONExtractArrayRaw(
                if(JSONHas(p, 'entities'), JSONExtractRaw(p, 'entities'),
                                           JSONExtractRaw(p, 'entitites')))) AS e
        FROM (
            SELECT arrayJoin(JSONExtractArrayRaw(posts)) AS p
            FROM file('__FILE__', JSONEachRow, 'posts String')
            SETTINGS input_format_json_read_objects_as_strings = 1,
                     input_format_json_read_arrays_as_strings = 1
        )
    )
)
