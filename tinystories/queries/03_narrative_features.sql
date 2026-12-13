-- Some stories were also told to show a narrative feature. This is the part of the prompt that
-- is not vocabulary, and it is what the paper uses to argue the models learn structure rather
-- than word statistics - a "Twist" requires planning the ending before writing the middle.
--
-- Most stories were given none; the combinations below are the ones that were.
SELECT arrayStringConcat(arraySort(features), ' + ') AS combination,
       count() AS stories,
       round(100 * count() / (SELECT count() FROM tinystories), 2) AS pct
FROM tinystories
WHERE notEmpty(features)
GROUP BY combination ORDER BY stories DESC LIMIT 1000;
