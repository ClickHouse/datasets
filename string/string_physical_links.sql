-- STRING's physical subnetwork: pairs with evidence that the two proteins bind or are in the same
-- complex, scored on the physical evidence alone. From protein.physical.links.full.v12.0.txt.gz.
ATTACH TABLE datasets.string_physical_links UUID 'c9f5c838-c1a2-59ce-b68e-36671ba0213a'
(
    tax_id UInt32,
    protein1 String,
    protein2 String,
    homology UInt16,
    experiments UInt16,
    experiments_transferred UInt16,
    database UInt16,
    database_transferred UInt16,
    textmining UInt16,
    textmining_transferred UInt16,
    combined_score UInt16
)
ENGINE = MergeTree
ORDER BY (tax_id, protein1, protein2)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
