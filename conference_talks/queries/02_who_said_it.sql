-- Every time somebody said ClickHouse, with a link that opens the talk at that moment. The link works for media.ccc.de.
SELECT t.date, t.title, t.speakers, formatReadableTimeDelta(s.start) AS at, s.text, concat(t.url, '#t=', toString(toUInt32(s.start))) AS link
FROM conference_talks_speech AS s
INNER JOIN conference_talks AS t ON t.talk_id = s.talk_id
WHERE hasToken(s.text, 'clickhouse')
ORDER BY t.date, s.start
LIMIT 1000;
