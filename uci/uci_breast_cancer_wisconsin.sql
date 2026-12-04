-- Breast Cancer Wisconsin (Diagnostic), Wolberg, Street and Mangasarian, 1995: 569 fine-needle
-- aspirates of breast masses, each described by ten features of its cell nuclei, measured from a
-- digitised image.
--
--     SELECT diagnosis, count(), round(avg(radius_mean), 2), round(avg(concave_points_worst), 3)
--     FROM datasets.uci_breast_cancer_wisconsin GROUP BY diagnosis
--
-- Each of the ten features comes three ways: the mean over the nuclei in the image, its standard
-- error, and the "worst" - the mean of the three largest values. The file lays them out as all
-- ten means, then all ten standard errors, then all ten worsts; the UCI API calls them radius1,
-- radius2, radius3, and the suffixes here say which is which. This is the dataset scikit-learn
-- ships as load_breast_cancer.
ATTACH TABLE datasets.uci_breast_cancer_wisconsin UUID '2540f9dc-795b-511e-b975-467eaf42bcdb'
(
    id UInt32 COMMENT 'Sample id, as in wdbc.data',
    diagnosis LowCardinality(String) COMMENT 'M malignant (212) or B benign (357)',
    radius_mean Float32, texture_mean Float32, perimeter_mean Float32, area_mean Float32,
    smoothness_mean Float32, compactness_mean Float32, concavity_mean Float32,
    concave_points_mean Float32, symmetry_mean Float32, fractal_dimension_mean Float32,
    radius_se Float32, texture_se Float32, perimeter_se Float32, area_se Float32,
    smoothness_se Float32, compactness_se Float32, concavity_se Float32,
    concave_points_se Float32, symmetry_se Float32, fractal_dimension_se Float32,
    radius_worst Float32, texture_worst Float32, perimeter_worst Float32, area_worst Float32,
    smoothness_worst Float32, compactness_worst Float32, concavity_worst Float32,
    concave_points_worst Float32, symmetry_worst Float32, fractal_dimension_worst Float32
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
