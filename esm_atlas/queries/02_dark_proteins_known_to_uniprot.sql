-- Which high-confidence metagenomic folds are also known sequences? The cluster representatives
-- whose exact sequence is in UniRef50 - matched by MD5 across datasets - against those found only in
-- environmental DNA.
SELECT
    count() AS representatives,
    countIf(u.cluster_id != '') AS also_in_uniref50,
    round(also_in_uniref50 / representatives * 100, 2) AS pct
FROM datasets.esm_atlas_hq_clusters AS e
LEFT JOIN (SELECT sequence_md5, cluster_id FROM datasets.uniref_clusters WHERE identity = 50) AS u
    ON u.sequence_md5 = e.sequence_md5;
