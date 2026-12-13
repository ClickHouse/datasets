-- The prefix top lists from the other end: the autonomous systems that carry the most of the popular
-- Web this week, by the weight OpenINTEL assigns them, with how many prefixes and names each holds.
SELECT
    week_start,
    asns,
    round(weight, 5) AS weight,
    length(prefixes) AS prefixes,
    length(domains) AS domains
FROM openintel_as_top_lists
WHERE ranking = 'ranked' AND week_start = (SELECT max(week_start) FROM openintel_as_top_lists)
ORDER BY weight DESC
LIMIT 1000;
