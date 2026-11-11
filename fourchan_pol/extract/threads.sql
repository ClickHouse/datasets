-- One row per thread, which is one row per line of the NDJSON.
--
-- Everything 4chan records about a thread lives on its opening post - the subject, the reply
-- counters, whether it was stickied or archived - and the opening post is the first element of
-- the array in every thread of the corpus. The toxicity summary is computed here, over the
-- thread's own posts, because doing it later means aggregating 134 million rows to answer a
-- question about 3.3 million threads.
SELECT thread, created, last_post, subject, semantic_url, posts, replies, images, unique_ips,
       sticky, closed, archived, archived_on, bumplimit, imagelimit, country,
       mean_toxicity, max_toxicity
FROM (
    SELECT
        ps[1] AS op,
        JSONExtractUInt(op, 'no') AS thread,
        toDateTime(JSONExtractUInt(op, 'time'), 'UTC') AS created,
        toDateTime(arrayMax(arrayMap(x -> JSONExtractUInt(x, 'time'), ps)), 'UTC') AS last_post,
        JSONExtractString(op, 'sub') AS subject,
        JSONExtractString(op, 'semantic_url') AS semantic_url,
        toUInt32(length(ps)) AS posts,
        toUInt32(JSONExtractUInt(op, 'replies')) AS replies,
        toUInt32(JSONExtractUInt(op, 'images')) AS images,
        toUInt32(JSONExtractUInt(op, 'unique_ips')) AS unique_ips,
        JSONExtractUInt(op, 'sticky') = 1 AS sticky,
        JSONExtractUInt(op, 'closed') = 1 AS closed,
        JSONExtractUInt(op, 'archived') = 1 AS archived,
        if(JSONHas(op, 'archived_on'),
           toDateTime(JSONExtractUInt(op, 'archived_on'), 'UTC'), NULL) AS archived_on,
        JSONExtractUInt(op, 'bumplimit') = 1 AS bumplimit,
        JSONExtractUInt(op, 'imagelimit') = 1 AS imagelimit,
        JSONExtractString(op, 'country') AS country,
        arrayMap(x -> JSONExtract(JSONExtractRaw(x, 'perspectives'), 'TOXICITY', 'Float32'),
                 arrayFilter(x -> startsWith(JSONExtractRaw(x, 'perspectives'), '{'), ps)) AS tox,
        if(empty(tox), NULL, toFloat32(arrayAvg(tox))) AS mean_toxicity,
        if(empty(tox), NULL, arrayMax(tox)) AS max_toxicity
    FROM (
        SELECT JSONExtractArrayRaw(posts) AS ps
        FROM file('__FILE__', JSONEachRow, 'posts String')
        SETTINGS input_format_json_read_objects_as_strings = 1,
                 input_format_json_read_arrays_as_strings = 1
    )
)
