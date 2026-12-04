-- User demographics. Only the two oldest releases have any: ml-100k (943 users) and ml-1m
-- (6,040). GroupLens stopped publishing demographics after that.
--
--     SELECT release, gender, count() FROM datasets.movielens_users GROUP BY release, gender
--
-- The two releases record age differently. ml-100k has the age in years. ml-1m has an age
-- bracket, coded by its lower bound - 1 means under 18, 18 means 18-24, then 25, 35, 45, 50
-- and 56 for 56 and over - and `age_range` spells it out. `age` is the number the release
-- gives in either case, so averaging it across the two releases is meaningless.
--
-- Occupation is a name in both. ml-100k gives the name; ml-1m gives a code from 0 to 20 and
-- the name here is the one its README assigns to that code, which is also kept in
-- `occupation_code`. The two vocabularies differ ('technician' against 'technician/engineer').
ATTACH TABLE datasets.movielens_users UUID '75c4bcf2-b2b0-5a9c-88a1-5c99fdd3190d'
(
    release LowCardinality(String),
    user_id UInt32,
    gender LowCardinality(String) COMMENT 'M or F',
    age UInt8 COMMENT 'ml-100k: years; ml-1m: the lower bound of the bracket',
    age_range LowCardinality(String) COMMENT 'ml-1m only: the bracket, e.g. 18-24',
    occupation LowCardinality(String),
    occupation_code Nullable(UInt8) COMMENT 'ml-1m only: the code users.dat gives',
    zip_code String COMMENT 'US ZIP code as typed; some are not five digits, a few are Canadian'
)
ENGINE = MergeTree
ORDER BY (release, user_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
