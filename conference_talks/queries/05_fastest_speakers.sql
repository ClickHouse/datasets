-- The fastest speakers: words per minute of speech, in talks of at least ten minutes.
SELECT round(sum(length(s.words)) / any(t.speech_seconds) * 60) AS words_per_minute, any(t.language) AS language,
       any(t.conference) AS conference, any(t.title) AS title, any(t.speakers) AS speakers
FROM conference_talks_speech AS s
INNER JOIN conference_talks AS t ON t.talk_id = s.talk_id
WHERE t.speech_seconds > 600
GROUP BY s.talk_id
ORDER BY words_per_minute DESC
LIMIT 1000;
