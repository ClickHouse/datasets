-- How to cite a case: the reporter, volume and page it was printed at.
--
-- A case often has several, because it was printed in more than one reporter - 347 U.S. 483
-- and 74 S. Ct. 686 and 98 L. Ed. 873 are all Brown v. Board of Education. `cluster_id`
-- points at the case in courtlistener_clusters.
ATTACH TABLE datasets.courtlistener_citations UUID '9757e540-0a04-58ab-8ec2-5a5b77eb588b'
(
    id UInt64,
    cluster_id UInt64,
    volume UInt32,
    reporter LowCardinality(String) COMMENT 'U.S., S. Ct., F.3d, N.E.2d',
    page String COMMENT 'A string, because some reporters number pages with letters',
    type UInt8 COMMENT '1 federal, 2 state, 3 state regional, 4 specialty, 5 early SCOTUS, 6 lexis, 7 westlaw, 8 neutral'
)
ENGINE = MergeTree
ORDER BY (cluster_id, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
