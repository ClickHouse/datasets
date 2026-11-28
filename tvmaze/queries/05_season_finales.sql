-- Do shows end on a high? For scripted shows with at least five rated episodes per season, the
-- average episode rating of a season's finale against the rest of that season.
SELECT
    count() AS seasons,
    round(avg(finale), 2) AS finale_rating,
    round(avg(rest), 2) AS rest_of_season_rating,
    round(countIf(finale > rest) / count() * 100, 1) AS finale_higher_pct
FROM
(
    SELECT
        e.show_id,
        e.season,
        argMax(e.rating, e.number) AS finale,
        (sum(e.rating) - finale) / (count() - 1) AS rest
    FROM tvmaze_episodes AS e
    INNER JOIN tvmaze_shows AS s ON s.id = e.show_id
    WHERE e.type = 'regular' AND e.rating IS NOT NULL AND s.type = 'Scripted'
      AND e.airdate < today()
    GROUP BY e.show_id, e.season
    HAVING count() >= 5
);
