-- Retweets, replies and quotes between pairs of accounts on Polish political Twitter, by week, April
-- 2021 to October 2022, with how many of them carried a conspiracy narrative and how strong the tie
-- between the two is. Behind "Virality Without Adhesion" (Matuszewski and Rams-Lugowski, 2026).
-- Zenodo 19016530, CC BY 4.0.
ATTACH TABLE datasets.twitter_conspiracy_ties UUID 'e112de6e-fba6-5019-9ddb-46281ff9c01e'
(
    account_a UInt64 COMMENT 'Keyed hash of the Twitter account id. The pair is unordered: who contacted whom is not in the source',
    account_b UInt64 COMMENT 'Keyed hash of the Twitter account id',
    week UInt16 COMMENT 'As in the source, 120 to 199',
    week_start Date COMMENT 'Monday of the week, reading week 1 as that of 2018-12-31. Inferred, see the README',
    contact_type LowCardinality(String) COMMENT 'retweet, reply or quote',
    conspiracy_count UInt32 COMMENT 'Contacts of this type in this week with a conspiracy narrative (ct_count)',
    other_count UInt32 COMMENT 'Contacts of this type in this week without one (non_ct_count)',
    pair_week_contacts UInt32 COMMENT 'All contacts of the pair in this week, of every type: repeated on up to three rows, do not sum',
    tie LowCardinality(String) COMMENT 'Strength of the tie, one per pair and contact type (class_tie)'
)
ENGINE = MergeTree
ORDER BY (account_a, account_b, week, contact_type)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
