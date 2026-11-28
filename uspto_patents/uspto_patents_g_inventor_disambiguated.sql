-- Inventors after PatentsView disambiguation: one inventor_id per person across all their patents.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_inventor_disambiguated UUID '4089dcdd-19f1-5736-a256-23c571c04839'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    inventor_sequence UInt32,
    inventor_id String COMMENT 'Disambiguated inventor; stable only within a release, see g_persistent_inventor',
    disambig_inventor_name_first String,
    disambig_inventor_name_last String,
    gender_code LowCardinality(String) COMMENT 'M, F or empty: PatentsViews name-based attribution, not a self-report',
    location_id String COMMENT 'Joins uspto_patents_g_location_disambiguated'
)
ENGINE = MergeTree
ORDER BY (patent_id, inventor_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Inventors after PatentsView disambiguation: one inventor_id per person across all their patents. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
