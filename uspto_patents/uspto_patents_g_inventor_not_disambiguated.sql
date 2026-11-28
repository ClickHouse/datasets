-- Inventors as written on the patent.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_inventor_not_disambiguated UUID '7230079f-8390-52e4-aeb0-6fa0ce62d0a1'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    inventor_sequence UInt32,
    inventor_id String,
    raw_inventor_name_first String,
    raw_inventor_name_last String,
    deceased_flag Nullable(Bool) COMMENT 'The source writes 0/1 in some years and TRUE/FALSE in others; both are read',
    rawlocation_id String
)
ENGINE = MergeTree
ORDER BY (patent_id, inventor_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Inventors as written on the patent. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
