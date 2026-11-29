-- The Hubbard U values OQMD applies (GGA+U) per element, oxidation state and ligand.
--
-- A faithful copy of the `hubbards` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. Licence: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_hubbards UUID '0304e2c5-d9af-5896-8abb-576b95a81357'
(
    id Int32,
    element_id String,
    convention String,
    ox Nullable(Float64),
    ligand_id Nullable(String),
    u Float64,
    l Int32
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
