-- SNP clusters: isolates whose genomes differ by few enough SNPs to be plausibly one outbreak or
-- one contamination source. One row per isolate in a cluster, from each organism group's
-- reference_target.cluster_list.tsv. An outbreak investigation starts from a cluster that holds
-- both clinical isolates and food or environmental ones.
ATTACH TABLE datasets.pathogen_clusters UUID 'd0ad794d-5a99-56fc-bf01-123a18c7255d'
(
    organism_group LowCardinality(String),
    pdg String,
    cluster String COMMENT 'SNP cluster id, PDS... with version',
    target_acc String COMMENT 'Isolate id; joins pathogen_isolates',
    biosample_acc String,
    gencoll_acc String COMMENT 'Assembly accession'
)
ENGINE = MergeTree
ORDER BY (organism_group, cluster, target_acc)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
