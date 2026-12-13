-- The stations that gained the most votes over the snapshots collected, and what they had at the
-- start. Votes only ever increase (the API says so, and one IP can vote for a station once in ten
-- minutes), so the difference between the first and last snapshot is the votes cast in between.
SELECT
    argMax(name, snapshot_date) AS name,
    argMax(countrycode, snapshot_date) AS countrycode,
    min(snapshot_date) AS first_day,
    max(snapshot_date) AS last_day,
    argMin(votes, snapshot_date) AS votes_then,
    argMax(votes, snapshot_date) AS votes_now,
    votes_now - votes_then AS gained
FROM datasets.radio_browser_stations
GROUP BY stationuuid
HAVING last_day > first_day
ORDER BY gained DESC
LIMIT 1000
