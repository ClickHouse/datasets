-- Bank Marketing, the later version (Moro, Cortez and Rita, 2014): the same bank's campaigns,
-- May 2008 to November 2010, ordered by date, with five social and economic indicators of the
-- month of the call.
--
--     SELECT euribor3m, count(), round(avg(y = 'yes'), 3) AS subscribed
--     FROM datasets.uci_bank_marketing_additional WHERE file = 'bank-additional-full.csv'
--     GROUP BY euribor3m ORDER BY count() DESC LIMIT 10
--
-- The repository files it under the same dataset as uci_bank_marketing, in bank-additional.zip,
-- but it is a different extract: 41,188 clients rather than 45,211, weekday of the call rather
-- than day of the month, and no balance. bank-additional.csv (4,119) is a 10% sample of
-- bank-additional-full.csv. pdays is 999 for a client not called before (the other version uses
-- -1). 'unknown' means missing, as in the source; duration is again not a fair predictor.
ATTACH TABLE datasets.uci_bank_marketing_additional UUID '2b99c594-f1a0-5fa4-85f1-1f7ae654b50a'
(
    file LowCardinality(String) COMMENT 'bank-additional-full.csv (all) or bank-additional.csv (a 10% sample)',
    row UInt32 COMMENT 'Record number within the file, from 1; the full file is in date order',
    age UInt8,
    job LowCardinality(String),
    marital LowCardinality(String),
    education LowCardinality(String),
    default LowCardinality(String),
    housing LowCardinality(String),
    loan LowCardinality(String),
    contact LowCardinality(String),
    month LowCardinality(String),
    day_of_week LowCardinality(String),
    duration UInt16 COMMENT 'Seconds; not known before the call, so not a fair predictor',
    campaign UInt8,
    pdays UInt16 COMMENT 'Days since the last contact of a previous campaign; 999 if none',
    previous UInt8,
    poutcome LowCardinality(String) COMMENT 'success, failure, nonexistent',
    emp_var_rate Float32 COMMENT 'Employment variation rate, quarterly',
    cons_price_idx Float32 COMMENT 'Consumer price index, monthly',
    cons_conf_idx Float32 COMMENT 'Consumer confidence index, monthly',
    euribor3m Float32 COMMENT 'Euribor 3-month rate, daily',
    nr_employed Float32 COMMENT 'Number of employees, quarterly, thousands',
    y LowCardinality(String) COMMENT 'Subscribed a term deposit: yes, no'
)
ENGINE = MergeTree
ORDER BY (file, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
