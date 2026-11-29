-- Every table of every mineral-deposit database the USGS publishes on mrdata.usgs.gov, in one
-- long table: one row per row of a source table, every column kept in `fields`.
--
-- Twenty-one databases share this table, told apart by `source` and, within one, by `file` (the
-- name of the table it came from - `main`, `minerals`, `ref`, `Commodity`, ...):
--
--   mrds                the full relational MRDS (35 tables + its data dictionary, 2019-03)
--   ardf                Alaska Resource Data File, 7,425 sites
--   usmin_topo          mine and prospect symbols from USGS topographic maps, every state
--   mineplant           active mines and mineral plants in the US (2003)
--   mineral_operations  mineral facilities outside the US (2010)
--   major_deposits      major mineral deposits of the world (OFR 2005-1294)
--   copper_smelters     world copper smelters (OFR 03-75)
--   porcu, sedcu, sedznpb, sedexmvt, vms, laterite, podchrome, sedau, carbonatite, ree,
--   phosphate, potash, asbestos, nicrpge
--                       the deposit-type compilations: grade and tonnage databases behind the
--                       USGS deposit models (porphyry copper, sediment-hosted copper,
--                       sediment-hosted zinc-lead, MVT and SEDEX lead-zinc, volcanogenic massive
--                       sulphide, Ni-Co laterite, podiform chromite, sediment-hosted gold,
--                       carbonatites, rare earths, phosphate, potash, asbestos, PGE-Ni-Cr)
--
-- **Why one long table and not seventy.** The databases have nothing in common but being lists of
-- deposits: each has its own columns, often its own names for the same thing (rec_id, rec_no,
-- recno, gid, site_id), and most have side tables of minerals or references keyed back to the
-- main one. Typed, that is about seventy tables that hardly anybody would join; long, it is one
-- that answers "what do the USGS databases say about this place" in a query, and any one table
-- is a `WHERE source = .. AND file = ..` with its columns as `fields['name']`.
--
-- Each source's data dictionary is in it too where the download ships one (`file = 'datadxny'`
-- or `'Datadxny'`): the description, units and type of every column of every table.
--
-- `latitude`/`longitude` are filled where the table has them (or, for the shapefile-only
-- downloads, from the shapes) and NULL elsewhere: a references table has no position. `datum`
-- says what they are in, from the download's .prj - ARDF is NAD27, about 100 m from WGS 84 in
-- Alaska - and is empty where the download does not say (the compilations state WGS 84 in
-- their metadata).
--
-- The USMIN mineral deposit database proper (USGS_*_US_CSV.zip, one per critical mineral) and
-- the Mineral Commodity Summaries are published on ScienceBase, which answers automated
-- clients with a Cloudflare challenge; they are not here. See the README.
--
-- Public domain (works of the United States government).
ATTACH TABLE datasets.usgs_mrdata_records UUID '9fbca9cb-57d1-5d89-9aae-d976d12c1edb'
(
    source LowCardinality(String) COMMENT 'Which database: mrds, ardf, usmin_topo, porcu, vms, ... (see the table comment)',
    file LowCardinality(String) COMMENT 'Which table of that database, by its file name without extension: main, minerals, ref, Commodity, Production, AK-point, ...',
    row_number UInt32 COMMENT 'Position of the row in its file, from 1. With source and file, the row''s identity',
    record_id String COMMENT 'The value of the column the table is keyed on (the first present of rec_id, rec_no, recno, site_id, gid, dep_id, ardf_num, id). Joins a side table to its main table; empty for a table with none of them',
    latitude Nullable(Float64) COMMENT 'Degrees, from the table''s own latitude column or the shapefile; NULL where the row has no position',
    longitude Nullable(Float64) COMMENT 'Degrees, west negative',
    datum LowCardinality(String) COMMENT 'The datum of latitude/longitude as the download''s .prj states it (D_North_American_1927, WGS_1984); empty where no .prj came with the table',
    fields Map(String, String) COMMENT 'Every column of the source row, by its source name, verbatim; empty values left out. fields[''depname''], fields[''oreton'']::Float64',
    outline MultiPolygon COMMENT 'usmin_topo polygon features only: the outline of the mapped area (tailings, pits, disturbed ground) in WGS 84; empty for everything else'
)
ENGINE = MergeTree
ORDER BY (source, file, record_id, row_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
