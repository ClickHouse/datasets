-- Latin name and variety of plant patents.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_botanic UUID 'c38a74b6-a7c5-5d0a-9fef-7b261c231980'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    latin_name String,
    plant_variety String
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Latin name and variety of plant patents. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
