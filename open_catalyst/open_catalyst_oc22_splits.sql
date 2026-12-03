-- OC22's official splits: which trajectories each task trains and validates on. The OC22 archive
-- carries them as six lists (trajectories/oc22/{train,val_id,val_ood}_{is2re,s2ef}_t.txt); the
-- mapping pickle behind open_catalyst_systems does not say, so its OC22 split column is empty.
-- A trajectory is usually in a list of both tasks. Join to open_catalyst_frames on member (or on
-- project = 'OC22' and system_id).
--
--     -- Frames of the OC22 S2EF-Total validation set, in-distribution.
--     SELECT count() FROM datasets.open_catalyst_frames
--     WHERE source = 'oc22_trajectories'
--       AND member IN (SELECT member FROM datasets.open_catalyst_oc22_splits WHERE task = 's2ef' AND split = 'val_id')
ATTACH TABLE datasets.open_catalyst_oc22_splits UUID '95e6960d-def4-51c5-ae47-c9e4881a64f7'
(
    task LowCardinality(String) COMMENT 'is2re or s2ef (the IS2RE-Total and S2EF-Total tasks)',
    split LowCardinality(String) COMMENT 'train, val_id or val_ood',
    member String COMMENT 'The trajectory file, as open_catalyst_frames.member',
    system_id String COMMENT 'As open_catalyst_frames.system_id and open_catalyst_systems.system_id'
)
ENGINE = MergeTree
ORDER BY (task, split, system_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
