-- Every match of a protein family, domain or site signature to a UniProtKB protein, from InterPro:
-- the signatures of its 13 member databases (Pfam, CDD, PANTHER, PROSITE, SMART, CATH-Gene3D,
-- SUPERFAMILY, NCBIfam, PIRSF, PRINTS, HAMAP, SFLD, AntiFam) and the InterPro entry that integrates
-- each, where there is one. One row per match location. From the release's uniprotkb_matches
-- Parquet files.
ATTACH TABLE datasets.interpro_matches UUID '75bf5f60-3c04-532d-8ff2-3f8006a38254'
(
    match_database LowCardinality(String) COMMENT 'PFAM, CDD, PANTHER, PROSITE_PROFILES, SMART, CATHGENE3D, ...',
    match_accession String COMMENT 'Signature id in that database, e.g. PF00155',
    match_short_name String,
    match_database_version LowCardinality(String),
    interpro_accession String COMMENT 'Integrating InterPro entry, IPR...; empty when the signature is not integrated',
    interpro_short_name String,
    interpro_type LowCardinality(String) COMMENT 'Family, Domain, Homologous_superfamily, Repeat, Site ...',
    protein_accession String COMMENT 'UniProtKB accession',
    protein_short_name String,
    reviewed Bool COMMENT 'Swiss-Prot',
    protein_length UInt32,
    organism LowCardinality(String),
    tax_id UInt32,
    location_start UInt32,
    location_end UInt32,
    location_fragments String COMMENT 'start-end-type triples for discontinuous matches'
)
ENGINE = MergeTree
ORDER BY (match_database, match_accession, protein_accession)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
