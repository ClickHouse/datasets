-- KDD Cup 1999 is mostly the same few rows, over and over.
--
-- Of the 4,898,431 connections in the full training file only 1,074,992 are distinct - 78%
-- repeats, the figure Tavallaee et al. (2009) reported when they built NSL-KDD to get rid of
-- them. Two denial-of-service floods, smurf and neptune, are 79% of all rows on their own, so a
-- classifier that recognises those two gets most of the benchmark right and has learned little
-- about intrusions. The labelled test set is as repetitive.
SELECT file,
       count() AS rows,
       uniqExact(cityHash64(* EXCEPT (file, row))) AS distinct_rows,
       round(1 - distinct_rows / rows, 3) AS duplicate_share,
       round(countIf(label = 'smurf') / rows, 3) AS smurf,
       round(countIf(label = 'neptune') / rows, 3) AS neptune,
       round(countIf(label = 'normal') / rows, 3) AS normal,
       uniqExact(label) AS labels
FROM uci_kddcup99
GROUP BY file
ORDER BY rows DESC;
