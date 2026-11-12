-- The six catalogues, where each came from, and what it cost to integrate.
SELECT f.family AS family,
       f.source_file AS source,
       f.orbits AS orbits,
       countIf(o.stability = 'S') AS stable,
       round(avg(o.period), 2) AS mean_period,
       sum(o.integration_steps) AS integrator_steps,
       substring(f.revision, 1, 12) AS revision
FROM three_body_files AS f
INNER JOIN three_body_orbits AS o ON o.family = f.family
GROUP BY family, source, orbits, revision
ORDER BY orbits DESC;
