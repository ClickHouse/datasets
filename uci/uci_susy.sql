-- SUSY (Baldi, Sadowski and Whiteson, 2014): five million simulated collision events, each
-- either one that produces supersymmetric particles (signal) or a background process.
--
--     SELECT label, count(), round(avg(met_rel), 3) AS met_rel, round(avg(m_r), 3) AS m_r
--     FROM datasets.uci_susy GROUP BY label
--
-- HIGGS's companion, from the same paper: eight kinematic features measured by the detector, then
-- ten derived by physicists. As with HIGGS, the test set is the last 500,000 rows of the file, so
-- `row > 4500000` is it; and the values are float32 written out in full, so Float32 is exact.
ATTACH TABLE datasets.uci_susy UUID 'e342b199-8a0d-582f-9ce3-818c42f93c9e'
(
    row UInt32 COMMENT 'Line number in SUSY.csv, from 1; rows above 4,500,000 are the test set',
    label UInt8 COMMENT '1 signal, 0 background',
    lepton_1_pt Float32, lepton_1_eta Float32, lepton_1_phi Float32,
    lepton_2_pt Float32, lepton_2_eta Float32, lepton_2_phi Float32,
    missing_energy_magnitude Float32, missing_energy_phi Float32,
    met_rel Float32, axial_met Float32, m_r Float32, m_tr_2 Float32, r Float32, mt2 Float32,
    s_r Float32, m_delta_r Float32, dphi_r_b Float32, cos_theta_r1 Float32
)
ENGINE = MergeTree
ORDER BY row
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
