-- The 293 franchises that have played in a league Retrosheet covers, with the three-letter
-- code the rest of the collection uses for them and the years they existed.
--
-- The code is a city abbreviation and is reused: BOS is the Red Sox now and was the Braves
-- until 1952, so joining on the code alone and ignoring the year will merge two franchises.
-- Leagues include the Negro Leagues, the Union Association, the Players League and the
-- Federal League, not only the American and the National.
ATTACH TABLE datasets.retrosheet_teams UUID 'b599ab6c-2506-5c9b-af6b-7d378080f20e'
(
    team LowCardinality(String),
    league LowCardinality(String),
    city String,
    nickname String,
    first_year UInt16,
    last_year UInt16
)
ENGINE = MergeTree
ORDER BY (team, first_year)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
