-- Which programs range widest, and who hosts them
-- Plays are joined to their show, and a program's breadth is the number of distinct artists it has
-- played over the number of songs it has aired - a crude measure of how much it repeats itself.
SELECT s.program_name AS program,
       count() AS songs,
       uniqExact(p.artist) AS artists,
       round(uniqExact(p.artist) / count(), 3) AS breadth,
       toDate(min(p.airdate)) AS first_play,
       toDate(max(p.airdate)) AS last_play,
       topK(5)(arrayStringConcat(s.host_names, ' & ')) AS main_hosts
FROM kexp_plays AS p FINAL
INNER JOIN kexp_shows AS s ON s.id = p.show_id
WHERE p.play_type = 'trackplay'
GROUP BY program
HAVING songs > 1000
ORDER BY breadth DESC;
