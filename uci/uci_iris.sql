-- Iris (Fisher, 1936): 150 flowers, three species, four measurements - in both versions UCI ships.
--
--     SELECT class, round(avg(petal_length), 2) AS petal_length, round(avg(petal_width), 2) AS petal_width
--     FROM datasets.uci_iris WHERE file = 'bezdekIris.data' GROUP BY class
--
-- The repository's zip carries two files, and they are not the same data. iris.data is the file
-- as it has been distributed since 1988; bezdekIris.data is the correction Bezdek et al. published
-- in 1999 ("Will the real iris data please stand up?"), which restores two flowers to the values
-- in Fisher's paper. They differ in exactly two rows:
--
--     row 35:  4.9,3.1,1.5,0.1  ->  4.9,3.1,1.5,0.2
--     row 38:  4.9,3.1,1.5,0.1  ->  4.9,3.6,1.4,0.1
--
-- Much of the literature used the first. Pick one with `file`; the default thing to do is
-- bezdekIris.data, which is what the UCI API's own CSV contains.
ATTACH TABLE datasets.uci_iris UUID '0ca76bc2-1dad-5861-9811-e85323d88a5f'
(
    file LowCardinality(String) COMMENT 'iris.data (as distributed since 1988) or bezdekIris.data (corrected, 1999)',
    row UInt16 COMMENT 'Line number in the file, from 1',
    sepal_length Float32 COMMENT 'cm',
    sepal_width Float32 COMMENT 'cm',
    petal_length Float32 COMMENT 'cm',
    petal_width Float32 COMMENT 'cm',
    class LowCardinality(String) COMMENT 'Iris-setosa, Iris-versicolor or Iris-virginica, 50 each'
)
ENGINE = MergeTree
ORDER BY (file, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
