-- Every disambiguated inventor id a patents inventor has had in each PatentsView release, one row per (patent, inventor, release). Unpivoted from one column per release.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_persistent_inventor UUID '93559b0f-18e1-5c60-819d-66ffe89dfe05'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    inventor_sequence UInt32,
    release_date Date COMMENT 'The PatentsView release, from the source column name disamb_inventor_id_<YYYYMMDD>',
    inventor_id String
)
ENGINE = MergeTree
ORDER BY (patent_id, inventor_sequence, release_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Every disambiguated inventor id a patents inventor has had in each PatentsView release, one row per (patent, inventor, release). Unpivoted from one column per release. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
