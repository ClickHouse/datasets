-- What the database covers, by tour: how far back it goes, how many matches, and how much of it
-- carries the point-by-point serve statistics that only the modern tour records.
SELECT
    tour,
    count() AS matches,
    min(tourney_date) AS earliest,
    max(tourney_date) AS latest,
    uniqExact(tourney_id) AS tournaments,
    round(100 * countIf(w_svpt > 0) / count(), 1) AS pct_with_stats,
    countIf(live = 1) AS still_being_played
FROM tennis_matches
GROUP BY tour
ORDER BY matches DESC;
