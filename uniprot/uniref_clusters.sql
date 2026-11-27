-- UniRef: every UniProt sequence clustered at 100%, 90% and 50% identity, one row per cluster
-- with its representative sequence.
--
-- UniRef100 merges identical sequences (and fragments of them), UniRef90 clusters UniRef100 at
-- 90% identity and 80% overlap, UniRef50 clusters UniRef90 at 50%. A UniRef50 cluster is roughly
-- "one protein family member across many species"; their count is the size of protein sequence
-- space at that resolution. Which cluster each UniProtKB entry is in: uniprot_idmapping.
ATTACH TABLE datasets.uniref_clusters UUID '8ee5c945-3014-5e99-a1a8-101541a8dbb2'
(
    identity UInt8 COMMENT '100, 90 or 50',
    cluster_id String COMMENT 'e.g. UniRef50_P04637',
    name String COMMENT 'Cluster name: the common protein name of the members',
    members UInt32 COMMENT 'Number of member sequences',
    common_taxon LowCardinality(String) COMMENT 'Lowest taxon shared by all members',
    common_tax_id UInt32,
    representative String COMMENT 'Entry name (UniProtKB) or UniParc id of the representative member',
    length UInt32 COMMENT 'Length of the representative sequence',
    sequence_md5 FixedString(16),
    sequence String CODEC(ZSTD(3)) COMMENT 'The representative sequence'
)
ENGINE = MergeTree
ORDER BY (identity, cluster_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
