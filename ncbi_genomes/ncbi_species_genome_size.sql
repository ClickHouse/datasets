-- How big a genome of each species is expected to be, which is how NCBI decides a submission is
-- the wrong size.
--
-- An assembly far outside its species' range is either contaminated, a mis-assembly, or filed under
-- the wrong name. NCBI derives the range from the assemblies it already holds, so `method` says
-- whether it was computed automatically or set by a curator, and `number_of_genomes` says how much
-- the range is worth believing: a bound from six genomes is a guess, one from six thousand is not.
ATTACH TABLE datasets.ncbi_species_genome_size UUID 'a39954bb-e2ae-5d08-8c63-13e838000b41'
(
    species_taxid UInt32,
    min_ungapped_length UInt64,
    max_ungapped_length UInt64,
    expected_ungapped_length UInt64,
    number_of_genomes UInt32,
    method LowCardinality(String),      -- automatic or manual
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY species_taxid
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
