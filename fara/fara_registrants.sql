-- Every person and firm that has registered with the US Justice Department as an agent of a
-- foreign principal under the Foreign Agents Registration Act, since the act took effect in 1938
-- (the register's earliest surviving dates are from 1942). One row per registration, active and
-- terminated alike: `termination_date` is empty for a registrant still active.
--
--     SELECT registration_number, name, registration_date FROM datasets.fara_registrants
--     WHERE termination_date IS NULL ORDER BY registration_date DESC LIMIT 20
--
-- The registration number is what every other FARA table joins on. One number in 7,114 (5769)
-- appears twice in the source with different termination dates; both rows are kept.
--
-- US Department of Justice, FARA Unit (efile.fara.gov bulk data), public domain.
ATTACH TABLE datasets.fara_registrants UUID '3029fba1-eb99-5ad1-90c1-a8dbc7fbb0aa'
(
    registration_number UInt32 COMMENT 'FARA registration number, assigned in order of registration',
    registration_date Date32,
    termination_date Nullable(Date32) COMMENT 'NULL while the registration is active',
    name String COMMENT 'Registrant: a firm, or a person as "Last, First"',
    business_name String,
    address_1 String,
    address_2 String,
    city String,
    state LowCardinality(String),
    zip String
)
ENGINE = MergeTree
ORDER BY registration_number
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
