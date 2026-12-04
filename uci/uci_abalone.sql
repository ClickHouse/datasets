-- Abalone (Nash et al., 1994): 4,177 abalone from Tasmania, and how old they are.
--
--     SELECT sex, round(avg(rings), 1) AS rings, round(avg(shell_weight), 3) AS shell_weight
--     FROM datasets.uci_abalone GROUP BY sex
--
-- Age is rings + 1.5 years, and counting rings means cutting the shell, staining it and looking
-- through a microscope - so the task is to predict it from the measurements. The original study
-- divided the continuous values by 200 before publishing them; the values here are as published,
-- so multiply by 200 for millimetres and grams.
ATTACH TABLE datasets.uci_abalone UUID '03f756e5-cbf6-5969-b00b-ef7cc2fc1c27'
(
    row UInt16 COMMENT 'Line number in abalone.data, from 1',
    sex LowCardinality(String) COMMENT 'M, F, or I for infant',
    length Float32 COMMENT 'Longest shell measurement, mm / 200',
    diameter Float32 COMMENT 'Perpendicular to length, mm / 200',
    height Float32 COMMENT 'With meat in the shell, mm / 200',
    whole_weight Float32 COMMENT 'Whole abalone, g / 200',
    shucked_weight Float32 COMMENT 'Weight of meat, g / 200',
    viscera_weight Float32 COMMENT 'Gut weight after bleeding, g / 200',
    shell_weight Float32 COMMENT 'After being dried, g / 200',
    rings UInt8 COMMENT 'Age is rings + 1.5 years'
)
ENGINE = MergeTree
ORDER BY row
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
