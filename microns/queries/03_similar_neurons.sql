-- Neurons that see like a given one: units ranked by the similarity of their digital twin readout weights.
WITH (SELECT readout_weights FROM microns_units ORDER BY cc_abs DESC LIMIT 1) AS target
SELECT session, scan_idx, unit_id, brain_area, round(pref_ori) AS preferred_orientation, round(gosi, 2) AS selectivity, 1 - cosineDistance(readout_weights, target) AS similarity
FROM microns_units
ORDER BY similarity DESC
LIMIT 1000;
