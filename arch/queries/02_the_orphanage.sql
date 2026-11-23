-- What nobody is looking after.
--
-- 14,968 of 126,002 AUR packages have no maintainer, and 9,755 are flagged out of date by a
-- user. The two overlap but are not the same: an orphan may still build perfectly, and a
-- maintained package can sit flagged for years.
--
-- The interesting group is the bottom-right - packages that are *popular*, *orphaned* and
-- *flagged*. Those are the ones where the AUR's model visibly fails: enough people use it
-- that somebody noticed it broke, and nobody has picked it up.
SELECT multiIf(maintainer = '' AND out_of_date > 0, 'orphaned AND flagged out of date',
               maintainer = '', 'orphaned',
               out_of_date > 0, 'flagged out of date',
               'maintained and not flagged') AS state,
       count() AS packages,
       round(100 * packages / (SELECT count() FROM arch_aur), 1) AS pct,
       round(avg(votes), 1) AS mean_votes,
       round(sum(popularity), 1) AS total_popularity,
       round(avg(dateDiff('day', last_modified, now())), 0) AS mean_days_since_touched
FROM arch_aur
GROUP BY state
ORDER BY packages DESC;
