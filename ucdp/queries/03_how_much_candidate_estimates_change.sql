-- How far the near-real-time candidate data can be trusted: each event's death toll as first
-- published in a monthly candidate release, against its final value in GED.
--
-- The event id survives from the candidate release into GED, so the two can be joined. An event
-- can also disappear (UCDP decided it was not organised violence, or merged it into another) -
-- `dropped` counts those, by the year of the monthly release.
WITH first AS (
    SELECT id, argMin(best, period_start) AS first_best, min(period_start) AS first_release
    FROM ucdp_ged_candidate
    WHERE release_kind = 'monthly'
    GROUP BY id
)
SELECT
    toYear(first.first_release) AS release_year,
    count() AS candidate_events,
    countIf(g.id = 0) AS dropped,
    round(dropped / candidate_events, 3) AS dropped_share,
    sumIf(first.first_best, g.id != 0) AS deaths_first_published,
    sumIf(g.best, g.id != 0) AS deaths_in_ged,
    round(deaths_in_ged / deaths_first_published, 3) AS revised_ratio,
    round(countIf(g.id != 0 AND g.best != first.first_best) / countIf(g.id != 0), 3) AS share_with_changed_toll
FROM first
LEFT JOIN ucdp_ged AS g ON g.id = first.id
WHERE first.first_release <= (SELECT toDate(concat(toString(max(year)), '-12-01')) FROM ucdp_ged)
GROUP BY release_year
ORDER BY release_year;
