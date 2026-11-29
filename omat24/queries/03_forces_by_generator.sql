-- How far from equilibrium each generator goes: the force on an atom, by subset.
--
-- At a relaxed structure every force is zero. The rattling temperature and the MD temperature set
-- how large they get, and that spread is the point of the dataset: the median atom of a
-- rattled-1000 structure is pushed far harder than one of rattled-300.
SELECT
    subset,
    count() AS atoms,
    round(quantile(0.5)(f), 3) AS median_force_ev_per_a,
    round(quantile(0.99)(f), 2) AS p99_force,
    round(max(f), 1) AS max_force
FROM
(
    SELECT subset, arrayJoin(arrayMap(v -> sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3]), forces)) AS f
    FROM omat24
    WHERE split = 'val'
)
GROUP BY subset
ORDER BY median_force_ev_per_a;
