-- KDD Cup 1999: network connections from a simulated US Air Force LAN, built by DARPA and MIT
-- Lincoln Laboratory in 1998, each labelled normal or as one of 39 attacks. The intrusion
-- detection benchmark, for better and - mostly - for worse.
--
--     SELECT file, attack_category, count() FROM datasets.uci_kddcup99 GROUP BY ALL ORDER BY ALL
--
-- Three labelled files, all here, told apart by `file`:
--
--   kddcup.data              4,898,431  the full training set
--   kddcup.data_10_percent     494,021  the 10% subset the competition was actually trained on
--   corrected                  311,029  the labelled test set
--
-- The subset is a subset: every one of its rows occurs in the full file. The test set is not
-- drawn from the same distribution, on purpose - the training files have 22 attack types, the
-- test set has 17 more, and that is what the competition was testing. The new ones have no
-- category in training_attack_types, the file that maps attacks to the four categories, so
-- `attack_category` is empty for them: 18,729 of the test set's 311,029 rows.
--
-- Why "for worse": the data is mostly duplicates. 78% of the full training file and 75% of the
-- test set are repeated rows (Tavallaee et al., 2009, who built NSL-KDD to fix it), and smurf
-- and neptune floods are 79% of the training rows, so accuracy on it says very little.
-- queries/04 measures both.
--
-- The repository's own zip does not contain these files any more - it holds symlinks where they
-- were - and kdd.ics.uci.edu refuses requests. They are loaded from the Wayback Machine's
-- captures of kdd.ics.uci.edu and scikit-learn's figshare mirror, and each is checked against the
-- SHA-1 the Wayback Machine recorded for the original. The labels end in a full stop in the
-- source ('normal.'); `label` is without it.
ATTACH TABLE datasets.uci_kddcup99 UUID 'e7cea762-894f-5bd1-b823-a4f32ca7aa1e'
(
    file LowCardinality(String) COMMENT 'kddcup.data, kddcup.data_10_percent or corrected',
    row UInt32 COMMENT 'Line number in the file, from 1',
    duration UInt32 COMMENT 'seconds',
    protocol_type LowCardinality(String),
    service LowCardinality(String),
    flag LowCardinality(String),
    src_bytes UInt64,
    dst_bytes UInt64,
    land UInt8,
    wrong_fragment UInt8,
    urgent UInt8,
    hot UInt16,
    num_failed_logins UInt8,
    logged_in UInt8,
    num_compromised UInt16,
    root_shell UInt8,
    su_attempted UInt8 COMMENT 'Documented as 0 or 1; the data also has 2',
    num_root UInt16,
    num_file_creations UInt16,
    num_shells UInt8,
    num_access_files UInt8,
    num_outbound_cmds UInt8 COMMENT 'Zero in every row of every file',
    is_host_login UInt8,
    is_guest_login UInt8,
    count UInt16 COMMENT 'Connections to the same host in the past two seconds',
    srv_count UInt16,
    serror_rate Float32,
    srv_serror_rate Float32,
    rerror_rate Float32,
    srv_rerror_rate Float32,
    same_srv_rate Float32,
    diff_srv_rate Float32,
    srv_diff_host_rate Float32,
    dst_host_count UInt16,
    dst_host_srv_count UInt16,
    dst_host_same_srv_rate Float32,
    dst_host_diff_srv_rate Float32,
    dst_host_same_src_port_rate Float32,
    dst_host_srv_diff_host_rate Float32,
    dst_host_serror_rate Float32,
    dst_host_srv_serror_rate Float32,
    dst_host_rerror_rate Float32,
    dst_host_srv_rerror_rate Float32,
    label LowCardinality(String) COMMENT 'normal, or the attack: smurf, neptune, back, ...',
    attack_category LowCardinality(String) COMMENT 'normal, dos, probe, r2l, u2r - or empty for an attack only the test set has'
)
ENGINE = MergeTree
ORDER BY (file, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
