-- CheckM's verdict on every prokaryotic assembly: how much of the genome is there, and how much of
-- what is there belongs to something else.
--
-- CheckM looks for the single-copy marker genes a lineage is expected to have exactly one of.
-- Markers missing means the assembly is incomplete; markers present more than once means two
-- organisms' reads were assembled together. The pair is the standard first filter on any
-- public-genome analysis - the usual bar is completeness above 90 and contamination below 5, and a
-- surprising share of the archive does not clear it.
--
-- Prokaryotes only: the marker sets do not exist for eukaryotes, so the table covers bacteria and
-- archaea and nothing else. Join to ncbi_assemblies on genbank_accession.
ATTACH TABLE datasets.ncbi_checkm UUID '6f62a106-c4b9-5ad8-bcd3-f192ee81f23b'
(
    genbank_accession String,
    refseq_accession String,
    taxid UInt32,
    species_taxid UInt32,
    organism_name String,
    species_name String,
    assembly_name String,
    completeness Nullable(Float32),   -- percent; null where CheckM could not run
    contamination Nullable(Float32),  -- percent, and can exceed 100
    marker_set String,                -- the lineage whose markers were used
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY (species_taxid, genbank_accession)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
