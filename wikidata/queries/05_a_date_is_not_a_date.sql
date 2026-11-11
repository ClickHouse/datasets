-- How much of each date Wikidata actually knows.
--
-- Times are stored as full ISO timestamps whatever is really known, so a year-only date arrives
-- as `+1952-01-01T00:00:00Z` and the month and the day are padding. `time_precision` says how
-- much of it is real: 11 a day, 10 a month, 9 a year, 8 a decade, 7 a century, 6 a millennium.
--
-- The consequence is visible in the second column. January is wildly over-represented among
-- dates of birth, and 1 January most of all, because that is what a year-only date looks like
-- to anything that reads the month. Any query that groups dates by month, day of week or season
-- without filtering `time_precision = 11` is measuring this artefact.
SELECT time_precision AS precision,
       multiIf(precision = 11, 'day', precision = 10, 'month', precision = 9, 'year',
               precision = 8, 'decade', precision = 7, 'century', precision = 6, 'millennium',
               toString(precision)) AS means,
       count() AS dates_of_birth,
       round(100 * countIf(substring(value, 7, 5) = '01-01') / count(), 1) AS pct_on_1_january
FROM wikidata_claims
WHERE property = 'P569' AND snaktype = 'value'
GROUP BY precision
ORDER BY dates_of_birth DESC;
