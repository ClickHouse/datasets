-- Every pathway in Reactome, the curated knowledgebase of biological pathways and reactions, for
-- human and the species its human pathways are projected to. From ReactomePathways.txt.
ATTACH TABLE datasets.reactome_pathways UUID '4e55db17-b6a1-561a-a775-b96fa2719969'
(
    pathway_id String COMMENT 'Reactome stable id, e.g. R-HSA-109581 (HSA = human)',
    name String,
    species LowCardinality(String),
    release UInt16 COMMENT 'Reactome release the table was loaded from'
)
ENGINE = MergeTree
ORDER BY pathway_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
