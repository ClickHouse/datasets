-- Which of HIGGS's 28 features tell a Higgs decay from background, taken one at a time.
--
-- The effect size is the difference of the class means in units of the feature's standard
-- deviation, over the 10.5 million training rows (the last 500,000 are the test set). The two
-- best are invariant masses physicists derive - m_bb and m_wwbb - and even they move the mean by
-- a third of a standard deviation: no single feature comes close to separating the classes,
-- which is why the dataset became the standard demonstration that deep networks can find the
-- combinations themselves.
SELECT feature,
       if(n <= 21, 'measured', 'derived') AS kind,
       round(avgIf(v, label = 1), 3) AS signal_mean,
       round(avgIf(v, label = 0), 3) AS background_mean,
       round((avgIf(v, label = 1) - avgIf(v, label = 0)) / stddevPop(v), 3) AS effect_size
FROM
(
    SELECT label,
           arrayJoin(arrayZip(range(1, 29),
               ['lepton_pt', 'lepton_eta', 'lepton_phi', 'missing_energy_magnitude', 'missing_energy_phi',
                'jet_1_pt', 'jet_1_eta', 'jet_1_phi', 'jet_1_btag', 'jet_2_pt', 'jet_2_eta', 'jet_2_phi', 'jet_2_btag',
                'jet_3_pt', 'jet_3_eta', 'jet_3_phi', 'jet_3_btag', 'jet_4_pt', 'jet_4_eta', 'jet_4_phi', 'jet_4_btag',
                'm_jj', 'm_jjj', 'm_lv', 'm_jlv', 'm_bb', 'm_wbb', 'm_wwbb'],
               [lepton_pt, lepton_eta, lepton_phi, missing_energy_magnitude, missing_energy_phi,
                jet_1_pt, jet_1_eta, jet_1_phi, jet_1_btag, jet_2_pt, jet_2_eta, jet_2_phi, jet_2_btag,
                jet_3_pt, jet_3_eta, jet_3_phi, jet_3_btag, jet_4_pt, jet_4_eta, jet_4_phi, jet_4_btag,
                m_jj, m_jjj, m_lv, m_jlv, m_bb, m_wbb, m_wwbb])) AS t,
           t.1 AS n, t.2 AS feature, t.3 AS v
    FROM uci_higgs
    WHERE row <= 10500000
)
GROUP BY n, feature
ORDER BY abs(effect_size) DESC;
