-- How VNDB's voters rate: the distribution of all votes, and how it moved over the years.
--
-- Votes are 10 to 100; the site shows them divided by ten. Users vote in whole points more often
-- than not, which is why 70 and 80 tower over 75.
SELECT
    toYear(date) AS year,
    count() AS votes,
    uniqExact(uid) AS voters,
    round(avg(vote) / 10, 2) AS avg_vote,
    round(countIf(vote % 10 = 0) / count(), 3) AS whole_point_share
FROM vndb_votes
GROUP BY year
ORDER BY year;
