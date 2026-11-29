-- How many DFT steps a relaxation takes, in each of the three projects.
--
-- Every frame of a trajectory is a full VASP calculation, so the length of a relaxation is its
-- cost. MOFs with a guest molecule (ODAC23) are several hundred atoms; oxide surfaces (OC22) and
-- adsorbates on intermetallics (OC20) fewer.
SELECT
    project,
    source,
    count() AS relaxations,
    round(avg(steps), 1) AS avg_steps,
    quantile(0.5)(steps) AS median_steps,
    quantile(0.99)(steps) AS p99_steps,
    max(steps) AS longest,
    round(avg(atoms), 1) AS avg_atoms
FROM
(
    SELECT project, source, system_id, count() AS steps, any(natoms) AS atoms
    FROM open_catalyst_frames
    WHERE source NOT LIKE 's2ef_%'
    GROUP BY project, source, system_id
)
GROUP BY project, source
ORDER BY project, source;
