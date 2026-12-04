-- HIGGS (Baldi, Sadowski and Whiteson, 2014): eleven million simulated collision events, each
-- either a Higgs boson decay (signal) or a process that looks like one (background).
--
--     -- The high-level features separate the classes; the raw kinematics barely do.
--     SELECT label, round(avg(m_bb), 3) AS m_bb, round(avg(m_wwbb), 3) AS m_wwbb, round(avg(lepton_pt), 3) AS lepton_pt
--     FROM datasets.uci_higgs GROUP BY label
--
-- The first 21 features are kinematic properties as the detector measures them; the last seven
-- are invariant masses that physicists derive from those to tell the two apart. The paper's point
-- was that a deep network given only the first 21 does as well as one given all 28.
--
-- The test set is defined by position: the last 500,000 rows of HIGGS.csv. So `row` is kept, and
-- `row > 10500000` is the test set every published result on this dataset is scored against.
--
-- Float32 is not a rounding. The file prints every value with eighteen significant digits, but
-- the values are single-precision floats written out in full - 8.692932128906250000e-01 is a
-- float32 exactly - and the loader checks that every one of the 319 million round-trips.
ATTACH TABLE datasets.uci_higgs UUID '2ddc7ab2-cda8-5382-ac5d-2167016d09b4'
(
    row UInt32 COMMENT 'Line number in HIGGS.csv, from 1; rows above 10,500,000 are the test set',
    label UInt8 COMMENT '1 signal, 0 background',
    lepton_pt Float32, lepton_eta Float32, lepton_phi Float32,
    missing_energy_magnitude Float32, missing_energy_phi Float32,
    jet_1_pt Float32, jet_1_eta Float32, jet_1_phi Float32, jet_1_btag Float32,
    jet_2_pt Float32, jet_2_eta Float32, jet_2_phi Float32, jet_2_btag Float32,
    jet_3_pt Float32, jet_3_eta Float32, jet_3_phi Float32, jet_3_btag Float32,
    jet_4_pt Float32, jet_4_eta Float32, jet_4_phi Float32, jet_4_btag Float32,
    m_jj Float32, m_jjj Float32, m_lv Float32, m_jlv Float32, m_bb Float32, m_wbb Float32, m_wwbb Float32
)
ENGINE = MergeTree
ORDER BY row
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
