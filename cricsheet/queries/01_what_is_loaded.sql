-- What is here, by format.
--
-- The distinct teams are counted with the -Array combinator rather than with
-- `uniqExact(arrayJoin(teams))`: an arrayJoin in the SELECT list multiplies the rows it is
-- selected with, so every match would be counted once per team and the totals would double.
SELECT match_type,
       count() AS matches,
       min(date) AS first,
       max(date) AS last,
       uniqExactArray(teams) AS teams
FROM cricsheet_matches
GROUP BY match_type
ORDER BY matches DESC;
