-- One ab-initio MD run, frame by frame: energy per atom, pressure and cell volume.
--
-- The frames of one run share their sid up to the final step number. This picks the validation run
-- with the most frames at 1000 K and follows it. The published frames are a subsample of the run,
-- so the step numbers have gaps.
WITH (
    SELECT replaceRegexpOne(sid, '_\\d+$', '') AS r
    FROM omat24
    WHERE split = 'val' AND subset = 'aimd-from-PBE-1000-npt'
    GROUP BY r
    ORDER BY count() DESC, r
    LIMIT 1
) AS run
SELECT
    frame,
    formula,
    round(energy / natoms, 4) AS ev_per_atom,
    round(-(stress[1] + stress[2] + stress[3]) / 3 * 160.21766, 2) AS pressure_gpa,
    round(abs(
        cell[1][1] * (cell[2][2] * cell[3][3] - cell[2][3] * cell[3][2])
      - cell[1][2] * (cell[2][1] * cell[3][3] - cell[2][3] * cell[3][1])
      + cell[1][3] * (cell[2][1] * cell[3][2] - cell[2][2] * cell[3][1])), 2) AS volume_a3
FROM omat24
WHERE split = 'val' AND subset = 'aimd-from-PBE-1000-npt' AND replaceRegexpOne(sid, '_\\d+$', '') = run
ORDER BY frame;
