-- Everyone who has filed to run for federal office since 1978: House, Senate and President.
--
-- One row a candidate a cycle, so a long-serving member appears once per election they stood
-- in. `cand_id` is stable across cycles, which is what makes a career countable.
ATTACH TABLE datasets.fec_candidates UUID 'c77e82e4-017d-5b1d-b8fe-9c9836ef9792'
(
    cycle UInt16 COMMENT 'The file this row came from, not necessarily the election being contested',
    cand_id LowCardinality(String) COMMENT 'Stable across cycles: H0AK00105, P80001571',
    name String COMMENT 'Surname first, as filed',
    party LowCardinality(String) COMMENT 'As the candidate declared it; DEM, REP, LIB, IND, and a long tail',
    election_year UInt16 COMMENT 'The year of the election being sought',
    office_state LowCardinality(String) COMMENT 'US for president',
    office LowCardinality(String) COMMENT 'H House, S Senate, P President',
    district LowCardinality(String) COMMENT '00 for statewide and for president',
    incumbent_challenger LowCardinality(String) COMMENT 'I incumbent, C challenger, O open seat',
    status LowCardinality(String) COMMENT 'C statutory candidate, F future, N not yet, P prior',
    principal_committee LowCardinality(String) COMMENT 'Their authorised committee; joins to fec_committees',
    street1 String, street2 String, city String, state LowCardinality(String), zip String
)
ENGINE = MergeTree
ORDER BY (cand_id, cycle)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
