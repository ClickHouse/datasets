-- Structural prototypes (rocksalt, perovskite, Heusler, ...) and an example structure of each.
--
-- A faithful copy of the `prototypes` table of the OQMD MySQL dump: the columns and types the dump's own CREATE
-- TABLE declares. Licence: CC BY 4.0 (oqmd.org/download). See oqmd/README.md for how the tables connect.
ATTACH TABLE datasets.oqmd_prototypes UUID 'b06b614c-cfc2-5e11-9e09-44c2ed012209'
(
    name String,
    structure_id Nullable(Int32),
    composition_id Nullable(String)
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
