-- What OMat24 is made of: the calculations by generator.
--
-- Almost none of these structures are at equilibrium. The rattled-* subsets displace every atom at
-- random (Boltzmann-weighted at 300, 500 or 1000 K), aimd-* are snapshots of ab-initio molecular
-- dynamics at 1000 K and 3000 K, and rattled-relax follows relaxations from rattled starts. sAlex is
-- the Alexandria subsample published alongside, near-equilibrium relaxation frames.
SELECT
    split,
    subset,
    count() AS calculations,
    uniqExactIf(parent_id, parent_id != '') AS parent_structures,
    round(avg(natoms), 1) AS avg_atoms,
    max(natoms) AS max_atoms,
    length(groupUniqArrayArray(elements)) AS elements_seen
FROM omat24
GROUP BY split, subset
ORDER BY split DESC, calculations DESC;
