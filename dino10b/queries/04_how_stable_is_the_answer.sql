-- Does the nearest neighbour survive more data?
--
-- For each query, the true nearest neighbour at one scale and at the next. When it changes,
-- the larger subset found something closer; when it does not, the extra vectors were no help
-- to that query. Across a hundred thousand queries this is a direct measurement of the
-- diminishing return of scale, and it is computed from the ground truth alone.
SELECT a.subset AS subset,
       b.subset AS next_subset,
       count() AS queries,
       countIf(a.neighbour != b.neighbour) AS changed,
       round(100 * countIf(a.neighbour != b.neighbour) / count(), 2) AS pct_changed
FROM (SELECT subset, query_id, neighbour FROM dino10b_ground_truth WHERE rank = 1) AS a
INNER JOIN (SELECT subset, query_id, neighbour FROM dino10b_ground_truth WHERE rank = 1) AS b
    ON a.query_id = b.query_id
WHERE b.subset = (SELECT min(subset) FROM dino10b_ground_truth WHERE subset > a.subset)
GROUP BY subset, next_subset
ORDER BY subset;
