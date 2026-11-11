-- One row per post. Each line of the NDJSON is a whole thread, so the posts are unnested here.
--
-- Two things in the source need working around and both are silent if you do not.
--
-- `perspectives` is a dictionary of seven scores on a post that has a comment and an **empty
-- list** on one that does not - 2% of posts, an image and nothing else. Reading it as an object
-- unconditionally yields zeros for those, which would drag every average down; the
-- `startsWith(.., '{')` test is what keeps them NULL.
--
-- `resto` is 0 on the opening post and the thread number on a reply, so the thread number is
-- `resto` or, when that is zero, the post's own number.
SELECT thread, no, time, com, sub, name, trip, poster_id, capcode,
       country, country_name, troll_country, since4pass,
       filename, ext, fsize, md5, width, height, filedeleted, spoiler,
       toxicity, severe_toxicity, inflammatory, profanity, insult, obscene, spam
FROM (
    SELECT
        JSONExtractUInt(p, 'no') AS no,
        if(JSONExtractUInt(p, 'resto') = 0, no, JSONExtractUInt(p, 'resto')) AS thread,
        toDateTime(JSONExtractUInt(p, 'time'), 'UTC') AS time,
        JSONExtractString(p, 'com') AS com,
        JSONExtractString(p, 'sub') AS sub,
        JSONExtractString(p, 'name') AS name,
        JSONExtractString(p, 'trip') AS trip,
        if(JSONHas(p, 'id'), JSONExtractString(p, 'id'),
           JSONExtractString(p, 'extracted_poster_id')) AS poster_id,
        JSONExtractString(p, 'capcode') AS capcode,
        JSONExtractString(p, 'country') AS country,
        JSONExtractString(p, 'country_name') AS country_name,
        JSONExtractString(p, 'troll_country') AS troll_country,
        toUInt16(JSONExtractUInt(p, 'since4pass')) AS since4pass,
        JSONExtractString(p, 'filename') AS filename,
        JSONExtractString(p, 'ext') AS ext,
        toUInt32(JSONExtractUInt(p, 'fsize')) AS fsize,
        JSONExtractString(p, 'md5') AS md5,
        toUInt16(JSONExtractUInt(p, 'w')) AS width,
        toUInt16(JSONExtractUInt(p, 'h')) AS height,
        JSONExtractUInt(p, 'filedeleted') = 1 AS filedeleted,
        JSONExtractUInt(p, 'spoiler') = 1 AS spoiler,
        JSONExtractRaw(p, 'perspectives') AS persp,
        startsWith(persp, '{') AS scored,
        if(scored, JSONExtract(persp, 'TOXICITY', 'Nullable(Float32)'), NULL) AS toxicity,
        if(scored, JSONExtract(persp, 'SEVERE_TOXICITY', 'Nullable(Float32)'), NULL) AS severe_toxicity,
        if(scored, JSONExtract(persp, 'INFLAMMATORY', 'Nullable(Float32)'), NULL) AS inflammatory,
        if(scored, JSONExtract(persp, 'PROFANITY', 'Nullable(Float32)'), NULL) AS profanity,
        if(scored, JSONExtract(persp, 'INSULT', 'Nullable(Float32)'), NULL) AS insult,
        if(scored, JSONExtract(persp, 'OBSCENE', 'Nullable(Float32)'), NULL) AS obscene,
        if(scored, JSONExtract(persp, 'SPAM', 'Nullable(Float32)'), NULL) AS spam
    FROM (
        SELECT arrayJoin(JSONExtractArrayRaw(posts)) AS p
        FROM file('__FILE__', JSONEachRow, 'posts String')
        SETTINGS input_format_json_read_objects_as_strings = 1,
                 input_format_json_read_arrays_as_strings = 1
    )
)
