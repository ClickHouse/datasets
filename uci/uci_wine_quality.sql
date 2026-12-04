-- Wine Quality (Cortez et al., 2009): 6,497 Portuguese vinho verde wines, red and white, their
-- physicochemical tests, and the median grade of at least three tasters, 0 to 10.
--
--     SELECT color, quality, count() FROM datasets.uci_wine_quality GROUP BY ALL ORDER BY ALL
--
-- Two files, one per colour - winequality-red.csv (1,599) and winequality-white.csv (4,898) -
-- with a header and semicolons rather than commas. No grade below 3 or above 9 was ever given,
-- and most are 5 or 6, so as a regression target it is very concentrated.
ATTACH TABLE datasets.uci_wine_quality UUID '465e0c34-a90c-511c-8483-8f3eb674c02d'
(
    color LowCardinality(String) COMMENT 'red or white, from the file',
    row UInt16 COMMENT 'Record number within its file, from 1',
    fixed_acidity Float32 COMMENT 'g(tartaric acid)/dm3',
    volatile_acidity Float32 COMMENT 'g(acetic acid)/dm3',
    citric_acid Float32 COMMENT 'g/dm3',
    residual_sugar Float32 COMMENT 'g/dm3',
    chlorides Float32 COMMENT 'g(sodium chloride)/dm3',
    free_sulfur_dioxide Float32 COMMENT 'mg/dm3',
    total_sulfur_dioxide Float32 COMMENT 'mg/dm3',
    density Float32 COMMENT 'g/cm3',
    ph Float32,
    sulphates Float32 COMMENT 'g(potassium sulphate)/dm3',
    alcohol Float32 COMMENT '% vol',
    quality UInt8 COMMENT 'Median of the tasters'' grades, 0 to 10'
)
ENGINE = MergeTree
ORDER BY (color, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
