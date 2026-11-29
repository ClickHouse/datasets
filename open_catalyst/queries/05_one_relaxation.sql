-- One relaxation, step by step: the energy falls and the largest force on a free atom goes to zero.
--
-- A relaxation is done when no movable atom feels more than a small force threshold; the move_mask
-- leaves out the fixed subsurface layers, whose forces never vanish. This follows the validation
-- trajectory closest to 100 steps long, with its adsorption energy against the system's reference.
WITH (
    SELECT system_id
    FROM open_catalyst_frames
    WHERE project = 'OC20' AND source = 'is2res_val_id_trajectories'
    GROUP BY system_id
    ORDER BY abs(count() - 100), system_id
    LIMIT 1
) AS sys
SELECT
    frame,
    formula,
    round(energy, 4) AS energy_ev,
    round(energy - (SELECT reference_energy FROM open_catalyst_systems WHERE project = 'OC20' AND system_id = sys), 3) AS adsorption_ev,
    round(arrayMax(arrayMap((f, free) -> if(free, L2Norm(f), 0), forces, move_mask)), 4) AS max_free_force
FROM open_catalyst_frames
WHERE project = 'OC20' AND source = 'is2res_val_id_trajectories' AND system_id = sys
ORDER BY frame;
