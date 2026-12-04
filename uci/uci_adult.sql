-- Adult ("Census Income"), Becker and Kohavi, 1996: 48,842 people from the 1994 US Current
-- Population Survey, and whether their income was above $50,000.
--
--     SELECT education, count(), round(avg(income = '>50K'), 3) AS share_over_50k
--     FROM datasets.uci_adult GROUP BY education ORDER BY share_over_50k DESC
--
-- Two files, the donors' own split: adult.data (32,561) for training and adult.test (16,281) for
-- testing. adult.test has two defects every loader trips on, and both are handled here:
--
--   - its first line is not data but '|1x3 Cross validator', left over from the MLC++ tool the
--     split was made with. It is skipped.
--   - its labels end in a full stop - '<=50K.' and '>50K.' - and the training file's do not. A
--     classifier trained on one and scored on the other gets every answer wrong. `income` is the
--     label without it, so the two files agree; `income_raw` is the label exactly as written.
--
-- Missing values are '?' in the source (the UCI API says NaN, which is wrong) and NULL here:
-- workclass, occupation and native_country are the only columns that have any.
ATTACH TABLE datasets.uci_adult UUID 'a305141b-122c-510a-8c1e-bb817490cefd'
(
    file LowCardinality(String) COMMENT 'adult.data (training) or adult.test (testing)',
    row UInt16 COMMENT 'Record number within the file, from 1, not counting adult.test''s junk first line',
    age UInt8,
    workclass LowCardinality(Nullable(String)),
    fnlwgt UInt32 COMMENT 'Final weight: the number of people the census believes this record represents',
    education LowCardinality(String),
    education_num UInt8,
    marital_status LowCardinality(String),
    occupation LowCardinality(Nullable(String)),
    relationship LowCardinality(String),
    race LowCardinality(String),
    sex LowCardinality(String),
    capital_gain UInt32,
    capital_loss UInt16,
    hours_per_week UInt8,
    native_country LowCardinality(Nullable(String)),
    income LowCardinality(String) COMMENT '<=50K or >50K, the same in both files',
    income_raw LowCardinality(String) COMMENT 'The label as written: adult.test adds a full stop'
)
ENGINE = MergeTree
ORDER BY (file, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
