-- STRING: every scored functional association between two proteins of the same organism, for
-- 12,535 organisms - one row per directed pair (each pair appears twice, A-B and B-A, as in the
-- source). The evidence channels are scored 0-1000; `combined_score` is STRING's probabilistic
-- combination of them. "_transferred" scores are transferred from homologous pairs in other
-- organisms. From protein.links.full.v12.0.txt.gz.
ATTACH TABLE datasets.string_links UUID '9e645674-dd64-5373-9544-cce51e8560f5'
(
    tax_id UInt32 COMMENT 'NCBI taxon of the organism (the prefix of the protein ids)',
    protein1 String COMMENT 'STRING protein id, <taxon>.<locus>, e.g. 9606.ENSP00000269305',
    protein2 String,
    neighborhood UInt16 COMMENT 'Genes adjacent in genomes',
    neighborhood_transferred UInt16,
    fusion UInt16 COMMENT 'Gene fusion events',
    cooccurence UInt16 COMMENT 'Phylogenetic co-occurrence',
    homology UInt16,
    coexpression UInt16,
    coexpression_transferred UInt16,
    experiments UInt16 COMMENT 'Experimental interaction evidence',
    experiments_transferred UInt16,
    database UInt16 COMMENT 'Curated pathway and complex databases',
    database_transferred UInt16,
    textmining UInt16,
    textmining_transferred UInt16,
    combined_score UInt16 COMMENT '0-1000; 400 is medium, 700 high, 900 highest confidence'
)
ENGINE = MergeTree
ORDER BY (tax_id, protein1, protein2)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
