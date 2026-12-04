-- Bank Marketing (Moro, Cortez and Rita, 2012): a Portuguese bank's telephone campaigns for term
-- deposits, May 2008 to November 2010 - one row per client contacted, and whether they subscribed.
--
--     SELECT month, count() AS calls, round(avg(y = 'yes'), 3) AS subscribed
--     FROM datasets.uci_bank_marketing WHERE file = 'bank-full.csv' GROUP BY month ORDER BY subscribed DESC
--
-- Two files in bank.zip: bank-full.csv (45,211, every client) and bank.csv (4,521), which the
-- documentation describes as 10% of them chosen at random, for algorithms too slow for the full
-- set. Count the full file or the sample, not both. The same campaigns with five economic
-- indicators added, and a different set of clients, are uci_bank_marketing_additional.
--
-- 'unknown' is the source's own value for missing, kept as it is - the API calls it NaN. pdays
-- is -1 for a client the campaign had not called before.
--
-- duration is the length of the call that is being predicted, so it is not known until the
-- outcome is: the documentation says to leave it out of any model meant to be realistic.
ATTACH TABLE datasets.uci_bank_marketing UUID '92bf08a0-4e93-51a4-9e33-dd888dadb724'
(
    file LowCardinality(String) COMMENT 'bank-full.csv (all clients) or bank.csv (a 10% sample of them)',
    row UInt32 COMMENT 'Record number within the file, from 1',
    age UInt8,
    job LowCardinality(String),
    marital LowCardinality(String),
    education LowCardinality(String),
    default LowCardinality(String) COMMENT 'Has credit in default: yes, no',
    balance Int32 COMMENT 'Average yearly balance, euros',
    housing LowCardinality(String) COMMENT 'Has a housing loan',
    loan LowCardinality(String) COMMENT 'Has a personal loan',
    contact LowCardinality(String) COMMENT 'cellular, telephone, unknown',
    day UInt8 COMMENT 'Day of the month of the last contact',
    month LowCardinality(String) COMMENT 'jan to dec; the year is not given',
    duration UInt16 COMMENT 'Seconds; not known before the call, so not a fair predictor',
    campaign UInt8 COMMENT 'Contacts in this campaign, including the last',
    pdays Int16 COMMENT 'Days since the last contact of a previous campaign; -1 if none',
    previous UInt16 COMMENT 'Contacts before this campaign',
    poutcome LowCardinality(String) COMMENT 'Outcome of the previous campaign: success, failure, other, unknown',
    y LowCardinality(String) COMMENT 'Subscribed a term deposit: yes, no'
)
ENGINE = MergeTree
ORDER BY (file, row)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
