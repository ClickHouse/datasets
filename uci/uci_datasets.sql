-- The UCI Machine Learning Repository's catalogue: one row per dataset it lists.
--
--     -- What the repository holds, by subject area and decade of creation.
--     SELECT area, intDiv(year_created, 10) * 10 AS decade, count() FROM datasets.uci_datasets
--     GROUP BY ALL ORDER BY area, decade
--
-- Everything but the licence comes from the repository's API, /api/dataset?id=<id>, one document
-- per dataset, and the document itself is kept in `api_json`. The licence is not in the API at
-- all; only the dataset's web page states it, so it is read from there.
--
-- The API describes the datasets as their donors described them, and is not always right about
-- the files. Numbers measured against the files loaded beside this table:
--
--   - num_instances says 4,000,000 for KDD Cup 1999, whose full training file has 4,898,431 rows.
--   - variables is in the wrong order for Covertype (Cover_Type, the target, sits between
--     Wilderness_Area1 and Wilderness_Area2; it is the last column of the file) and for Auto MPG.
--   - variables has entries with an empty name for HIGGS, SUSY and KDD Cup 1999 - 28, 18 and 42
--     of them - so the column names of those tables come from the dataset's own description.
--   - missing_values_symbol says NaN for Adult, Mushroom and Heart Disease, which use '?'.
--   - Heart Disease types oldpeak as Integer; it is a decimal (2.3, 3.5).
ATTACH TABLE datasets.uci_datasets UUID '565f870e-19ec-5397-98d0-f8e307296b2c'
(
    id UInt32 COMMENT 'The repository''s dataset id, as in archive.ics.uci.edu/dataset/<id>',
    name String,
    repository_url String,
    data_url String COMMENT 'A CSV the repository serves for the dataset, where it has made one; empty for most',
    abstract String,
    area LowCardinality(String) COMMENT 'Subject area: Biology, Business, Computer Science, ...',
    tasks Array(LowCardinality(String)) COMMENT 'Classification, Regression, Clustering, ...',
    characteristics Array(LowCardinality(String)) COMMENT 'Tabular, Multivariate, Time-Series, Image, ...',
    feature_types Array(LowCardinality(String)) COMMENT 'Real, Integer, Categorical',
    num_instances UInt64,
    num_features Nullable(UInt32),
    demographics Array(String) COMMENT 'Variables the donor marked as demographic: Age, Sex, Race, ...',
    target_columns Array(String),
    index_columns Array(String),
    has_missing_values LowCardinality(String),
    missing_values_symbol String,
    year_created Nullable(UInt16),
    last_updated Nullable(Date),
    doi String,
    creators Array(String),
    intro_paper Tuple(title String, authors String, venue String, year Nullable(UInt16), doi String, url String),
    variables Array(Tuple(name String, role LowCardinality(String), type LowCardinality(String),
                          demographic String, description String, units String, missing_values LowCardinality(String))),
    summary String,
    purpose String,
    funded_by String,
    instances_represent String,
    recommended_data_splits String,
    sensitive_data String,
    preprocessing_description String,
    variable_info String,
    citation String,
    external_url String,
    licence LowCardinality(String) COMMENT 'As the dataset''s page states it, e.g. ''Creative Commons Attribution 4.0 International (CC BY 4.0)''',
    licence_url String COMMENT 'The creativecommons.org licence the page links to, e.g. https://creativecommons.org/licenses/by/4.0/legalcode',
    api_json String COMMENT 'The API document, as returned'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
