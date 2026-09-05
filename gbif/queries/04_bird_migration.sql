-- Latitude of Barn Swallow observations by month: migration between hemispheres.
SELECT toMonth(eventdate) AS month, round(avg(lat), 1) AS mean_latitude, count() AS records FROM gbif_occurrences WHERE species = 'Hirundo rustica' AND year >= 2015 GROUP BY month ORDER BY month;
