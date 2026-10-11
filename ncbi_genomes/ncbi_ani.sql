-- Average nucleotide identity against type material: NCBI's check that an assembly is the species
-- its submitter says it is.
--
-- A type strain is the physical specimen that defines a prokaryotic species name. ANI is the
-- average identity over the aligned part of two genomes, and ~95% is the conventional species
-- boundary. NCBI computes every prokaryotic assembly against the type assemblies and records both
-- what the submitter declared and what the genome actually matches best. When those disagree,
-- `taxonomy_check_status` is not OK and the organism in the archive is misnamed - which is common
-- enough to matter and is exactly what this table is for.
--
-- Coverage columns are the fraction of each genome that aligned; a high ANI over a tiny coverage is
-- not a species match. 'na' throughout means not computed, and arrives as null rather than zero.
ATTACH TABLE datasets.ncbi_ani UUID '860d1841-dac8-5ffd-883e-61f1a2d7b535'
(
    genbank_accession String,
    refseq_accession String,
    taxid UInt32,
    species_taxid UInt32,
    organism_name String,
    species_name String,
    assembly_name String,
    assembly_type_category LowCardinality(String),
    excluded_from_refseq String,
    declared_type_assembly String,            -- the type assembly for the name the submitter gave
    declared_type_organism_name String,
    declared_type_category LowCardinality(String),
    declared_type_ani Nullable(Float32),      -- percent identity to that type
    declared_type_qcoverage Nullable(Float32),
    declared_type_scoverage Nullable(Float32),
    best_match_type_assembly String,          -- the type it actually resembles most
    best_match_species_taxid UInt32,
    best_match_species_name String,
    best_match_type_category LowCardinality(String),
    best_match_type_ani Nullable(Float32),
    best_match_type_qcoverage Nullable(Float32),
    best_match_type_scoverage Nullable(Float32),
    best_match_status LowCardinality(String),
    comment String,
    taxonomy_check_status LowCardinality(String),  -- OK, Inconclusive, Failed...
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY (species_taxid, genbank_accession)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
