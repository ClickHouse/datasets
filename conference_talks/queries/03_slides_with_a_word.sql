-- Slides that mention Kubernetes, and how long each stayed on the screen.
SELECT t.date, t.conference, t.title, round(s.end - s.start) AS seconds, s.text
FROM conference_talks_slides AS s
INNER JOIN conference_talks AS t ON t.talk_id = s.talk_id
WHERE hasToken(s.text, 'kubernetes')
ORDER BY t.date, t.talk_id, s.start
LIMIT 1000;
