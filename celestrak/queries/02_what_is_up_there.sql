-- Payload, spent rocket body, or debris - and how much of each has come back down. Roughly two
-- thirds of everything ever cataloged has re-entered; what is left is the problem.
SELECT
    object_type,
    countIf(decay_date = toDate32('1970-01-01')) AS in_orbit,
    countIf(decay_date != toDate32('1970-01-01')) AS decayed,
    count() AS ever,
    round(100 * countIf(decay_date = toDate32('1970-01-01')) / count(), 1) AS pct_still_up
FROM celestrak_satcat GROUP BY object_type ORDER BY ever DESC;
