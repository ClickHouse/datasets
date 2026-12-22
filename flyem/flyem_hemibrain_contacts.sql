-- Hemibrain: where traced neurons touch each other, synapse or not, and how large each contact is.
ATTACH TABLE datasets.flyem_hemibrain_contacts UUID '61a42327-beef-5d74-a6c5-26f09592c67f'
(
    body_a UInt64, body_b UInt64, x UInt32 COMMENT 'Voxels of 8 nm', y UInt32, z UInt32, contact_voxels UInt32
)
ENGINE = MergeTree
ORDER BY (body_a, body_b)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
