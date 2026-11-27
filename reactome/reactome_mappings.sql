-- Which genes, proteins and chemicals take part in which Reactome pathways and reactions: the
-- <source>2Reactome files stacked, one row per (identifier, pathway or reaction).
--   source: UniProt, Ensembl, NCBI (Gene), ChEBI, GtoP (Guide to Pharmacology)
--   level:  lowest     - the lowest-level pathway the entity is annotated to (<source>2Reactome.txt)
--           all_levels - that pathway and every ancestor (<source>2Reactome_All_Levels.txt)
--           reaction   - the individual reactions (<source>2ReactomeReactions.txt)
ATTACH TABLE datasets.reactome_mappings UUID 'aa4dd819-6f28-5bc9-9b13-f0990a31805c'
(
    source LowCardinality(String),
    level LowCardinality(String),
    identifier String COMMENT 'UniProt accession, Ensembl id, NCBI Gene id, ChEBI id or GtoP id',
    target_id String COMMENT 'Reactome pathway or reaction stable id',
    target_name String,
    evidence LowCardinality(String) COMMENT 'TAS (traceable author statement, curated) or IEA (inferred electronically, projected from human)',
    species LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (source, level, identifier, target_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
