-- How batters get out, and how that differs between the formats. Caught dominates everywhere;
-- the interesting part is how much more often a Test batter is bowled or leg before.
SELECT m.match_type AS format,
       d.wicket_kind AS how,
       count() AS wickets,
       round(100 * count() / sum(count()) OVER (PARTITION BY m.match_type), 1) AS pct
FROM cricsheet_deliveries AS d
INNER JOIN cricsheet_matches AS m ON m.match_id = d.match_id
WHERE d.wicket_kind != ''
GROUP BY format, how
ORDER BY format, wickets DESC;
