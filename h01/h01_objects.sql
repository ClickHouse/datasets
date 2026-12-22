-- H01: every object of the c2 agglomeration (20201123): size, bounding box, and which objects it
-- touches and by how much - the contact graph of a piece of human brain.
ATTACH TABLE datasets.h01_objects UUID '3b74b90e-98dc-5e01-9321-1936254620c9'
(
    id UInt64,
    voxels UInt64,
    x UInt32 COMMENT 'Bounding box start, voxels', y UInt32, z UInt32,
    size_x UInt32, size_y UInt32, size_z UInt32,
    neighbors Array(UInt64) CODEC(ZSTD(1)) COMMENT 'Objects it touches; 0 is the background',
    contacts Array(UInt32) CODEC(ZSTD(1)) COMMENT 'Voxels of contact with each of neighbors'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
