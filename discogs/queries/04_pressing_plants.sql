-- Who actually made the records. The company credits carry roles like "Pressed By", "Mastered At" and
-- "Recorded At", which is the sort of thing that exists nowhere else in structured form.
SELECT
    c.4 AS role,
    c.2 AS company,
    count() AS releases
FROM discogs_releases
ARRAY JOIN companies AS c
WHERE role IN ('Pressed By', 'Mastered At', 'Recorded At', 'Lacquer Cut At')
GROUP BY role, company
ORDER BY releases DESC
LIMIT 1000;
