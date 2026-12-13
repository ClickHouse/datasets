-- The busiest people in main casts: who has been a regular on the most shows, playing a
-- character (not appearing as themselves), and their span of years. Counted in distinct shows:
-- a voice actor on The Simpsons has hundreds of credits, one per character.
SELECT
    p.name,
    p.country_code,
    p.birthday,
    uniqExact(c.show_id) AS shows,
    count() AS characters,
    min(s.premiered) AS first_show,
    max(coalesce(s.ended, today())) AS last_show,
    groupUniqArray(5)(s.name) AS some_shows
FROM tvmaze_cast AS c
INNER JOIN tvmaze_people AS p ON p.id = c.person_id
INNER JOIN tvmaze_shows AS s ON s.id = c.show_id
WHERE NOT c.self
GROUP BY p.id, p.name, p.country_code, p.birthday
ORDER BY shows DESC
LIMIT 1000;
