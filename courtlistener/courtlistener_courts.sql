-- Every court CourtListener covers: federal, state, territorial, tribal and defunct.
--
-- `id` is the short slug the rest of the collection joins on - `scotus`, `ca9`, `nc`.
ATTACH TABLE datasets.courtlistener_courts UUID 'baa16d89-111d-5c51-8c6b-4829a7cc55f6'
(
    id LowCardinality(String),
    full_name String,
    short_name String,
    citation_string String COMMENT 'How the court is abbreviated in a citation: N.C., 9th Cir.',
    jurisdiction LowCardinality(String) COMMENT 'F federal appellate, FD federal district, FB bankruptcy, S state supreme, SA state appellate, ST state trial, and so on',
    url String,
    start_date Date32 COMMENT 'When the court was established, where it is known',
    end_date Date32 COMMENT 'When it was abolished; the default for a court still sitting',
    in_use Bool COMMENT 'Whether CourtListener is actively collecting from it',
    has_opinion_scraper Bool,
    has_oral_argument_scraper Bool,
    position Float64 COMMENT 'The order courts are listed in, roughly federal-first',
    parent_court_id LowCardinality(String),
    fjc_court_id String,
    pacer_court_id String,
    notes String,
    date_modified DateTime
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
