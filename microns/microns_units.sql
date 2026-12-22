-- MICrONS: the neurons recorded in vivo by calcium imaging before the tissue was sectioned: 104,171 units
-- of 13 scans, with where each one is and how it is tuned, from the digital twin model (v2 export).
ATTACH TABLE datasets.microns_units UUID '7fed5808-f196-53dc-a0af-eb7ccb28fdf1'
(
    session UInt8, scan_idx UInt8, unit_id UInt32,
    x Float32 COMMENT 'Micrometers, posterior to anterior', y Float32 COMMENT 'Micrometers, lateral to medial', z Float32 COMMENT 'Micrometers, superficial to deep',
    brain_area LowCardinality(String) COMMENT 'V1, LM, AL or RL',
    field UInt8 COMMENT 'Imaging plane of the scan',
    cc_abs Float32 COMMENT 'Test set correlation of the model with the recording',
    cc_max Float32 COMMENT 'Upper bound of cc_abs given the variability of the neuron',
    cc_norm Float32 COMMENT 'cc_abs / cc_max',
    osi Float32 COMMENT 'Orientation selectivity index', dsi Float32 COMMENT 'Direction selectivity index',
    gosi Float32 COMMENT 'Global orientation selectivity index', gdsi Float32 COMMENT 'Global direction selectivity index',
    pref_ori Float32 COMMENT 'Preferred orientation, degrees 0-180; a vertical bar is 0', pref_dir Float32 COMMENT 'Preferred direction, degrees 0-360; rightward is 0',
    readout_x Float32 COMMENT 'Receptive field center, -1 (left) to 1 (right)', readout_y Float32 COMMENT 'Receptive field center, -1 (top) to 1 (bottom)',
    readout_weights Array(Float32) CODEC(ZSTD(1)) COMMENT '512 weights: what the neuron responds to, as an embedding'
)
ENGINE = MergeTree
ORDER BY (session, scan_idx, unit_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
