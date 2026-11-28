-- One row per programme: the five n-gram files of one recording, summarised.
--
-- This is the bridge from the n-gram rows back to the TV News Archive. identifier is the source
-- file name without its n-gram suffix, which is the programme's identifier in the archive
-- (https://archive.org/details/<identifier>), and it is the only place that name survives: the
-- n-gram rows carry the channel as GDELT spells it (CNN) and the archive's own recording name
-- (CNNW) is only in the file name. It also answers "how long, and how many words" per programme
-- without scanning twenty-eight billion rows.
--
-- A programme whose five files held no rows at all has no row here; the ledger counts it among
-- the files loaded.
ATTACH TABLE datasets.gdelt_tv_shows UUID '4a8acb95-1296-5396-9785-2f620bb39d60'
(
    identifier String COMMENT 'TV News Archive identifier, e.g. CNNW_20241002_000000_Debate_Night_in_America; https://archive.org/details/<identifier> where the item still exists (some early ones do not)',
    archive_station LowCardinality(String) COMMENT 'the recording''s station as the archive names it (CNNW, FOXNEWSW, MSNBCW for the West Coast feeds)',
    station LowCardinality(String) COMMENT 'the channel as the n-gram rows name it; joins gdelt_tv_ngrams.station',
    show_start DateTime('UTC') COMMENT 'scheduled start, UTC, from the identifier; joins gdelt_tv_ngrams.show_start',
    show String COMMENT 'programme title as the n-gram rows give it, which can differ from the one in the identifier; empty where the archive had none (all of 2009, 40-50% of 2011-2012)',
    day Date COMMENT 'the daily inventory the programme was listed in (the UTC day it started)',
    first_block DateTime('UTC') COMMENT 'first ten-minute block with captions',
    last_block DateTime('UTC') COMMENT 'last ten-minute block with captions. Not the end of the programme: a recording can carry stray blocks hours later (a C-SPAN3 lecture of 2024-10-09 has blocks across 27 hours), so use blocks for length',
    blocks UInt16 COMMENT 'ten-minute blocks with captions; blocks * 10 is the captioned length in minutes, near enough',
    ngram_files UInt8 COMMENT 'how many of the five n-gram files had rows (36 programmes in the archive are listed with fewer than five files)',
    rows UInt64 COMMENT 'rows of this programme in gdelt_tv_ngrams, all five n',
    words UInt64 COMMENT 'words captioned: the sum of count over its 1-grams'
)
ENGINE = MergeTree
ORDER BY (station, show_start, identifier)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600
COMMENT 'GDELT Television News Ngram 2.0: one row per TV News Archive programme, with its archive identifier, captioned length and word count';
