-- Deaths in organised violence every year since 1989, by type: state-based conflict, non-state
-- conflict between armed groups, and one-sided violence against civilians.
--
-- GED covers up to the end of last year. The current year comes from the newest cumulative
-- candidate release plus the monthly releases after it, so the last row is provisional and
-- incomplete - it is the year so far, from data UCDP has not yet reviewed.
--
-- The spikes are the history of the period: 1994 is the Rwandan genocide (one-sided), the 2010s
-- Syria, and from 2021 Ethiopia (Tigray) and then Ukraine pushed state-based deaths to their
-- highest since the Cold War.
WITH
    (SELECT max(period_end) FROM ucdp_ged_candidate WHERE release_kind = 'cumulative') AS cumulative_end,
    (SELECT argMax(release, period_end) FROM ucdp_ged_candidate WHERE release_kind = 'cumulative') AS cumulative,
    events AS (
        SELECT year, type_of_violence, best, 'GED' AS source FROM ucdp_ged
        UNION ALL
        SELECT year, type_of_violence, best, 'candidate' FROM ucdp_ged_candidate
        WHERE year > (SELECT max(year) FROM ucdp_ged)
          AND (release = cumulative OR (release_kind = 'monthly' AND period_start > cumulative_end))
    )
SELECT
    year,
    any(source) = 'candidate' AS provisional,
    sumIf(best, type_of_violence = 1) AS state_based,
    sumIf(best, type_of_violence = 2) AS non_state,
    sumIf(best, type_of_violence = 3) AS one_sided,
    sum(best) AS total
FROM events
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'state_based, non_state, one_sided';
