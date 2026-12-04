-- Wine (Forina et al., 1988): chemical analysis of 178 wines from three cultivars grown in the
-- same region of Italy.
--
--     SELECT class, round(avg(alcohol), 2) AS alcohol, round(avg(proline)) AS proline
--     FROM datasets.uci_wine GROUP BY class ORDER BY class
--
-- The class is the first column of the file, not the last. The thirteen measurements are on very
-- different scales - proline is in the hundreds, hue around 1 - so distance-based methods need
-- them standardised first; that is half of why this dataset is in every tutorial.
ATTACH TABLE datasets.uci_wine UUID '72199aa6-8ecc-5d9f-a9ff-9ac52231e158'
(
    row UInt16 COMMENT 'Line number in wine.data, from 1',
    class UInt8 COMMENT 'Cultivar, 1 to 3: 59, 71 and 48 wines',
    alcohol Float32,
    malic_acid Float32,
    ash Float32,
    alcalinity_of_ash Float32,
    magnesium UInt16,
    total_phenols Float32,
    flavanoids Float32,
    nonflavanoid_phenols Float32,
    proanthocyanins Float32,
    color_intensity Float32,
    hue Float32,
    od280_od315_of_diluted_wines Float32,
    proline UInt16
)
ENGINE = MergeTree
ORDER BY row
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
