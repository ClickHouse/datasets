-- MICrONS: the skeletons of the neurons of minnie65 (v661) as SWC nodes: a tree of points along the axon
-- and the dendrites, each with its radius and its parent.
ATTACH TABLE datasets.microns_skeleton_nodes UUID '1d37ebfc-4319-540b-9c8c-4d4b5f299ab1'
(
    nucleus_id UInt32,
    root_id UInt64,
    node UInt32,
    parent Int32 COMMENT '-1 at the root',
    type UInt8 COMMENT 'SWC compartment: 1 soma, 2 axon, 3 basal dendrite, 4 apical dendrite',
    x Float32 COMMENT 'Micrometers', y Float32 COMMENT 'Micrometers, grows with cortical depth', z Float32 COMMENT 'Micrometers',
    radius Float32 COMMENT 'Micrometers'
)
ENGINE = MergeTree
ORDER BY (nucleus_id, root_id, node)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
