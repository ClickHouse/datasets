-- GDELT Television News Ngram 2.0: how often each word and phrase of one to five words was spoken,
-- per station, per ten-minute block, in the closed captions of the Internet Archive's TV News
-- Archive, 2009-06 to 2024-10.
--
-- One row is one source row: an n-gram, a station, a ten-minute block and the count of that n-gram
-- in that block of one programme. Nothing is aggregated on the way in, so summing count over any
-- slice gives the number GDELT's own TV API would.
--
-- The sort key leads with (n, ngram) because the question this table exists for is "how often was
-- this word said, where and when" - a lookup by phrase that then reads a narrow range rather than
-- twenty-eight billion rows. Station and time follow so that a word over time on one channel is a
-- contiguous read too. A query that does not name an ngram (the top words of one day) scans
-- everything; queries/ shows how to keep that bounded with n and a time filter.
ATTACH TABLE datasets.gdelt_tv_ngrams UUID '1bc77684-385a-5662-a86f-a033bd107cd1'
(
    n UInt8 COMMENT 'words in the n-gram, 1 to 5 - which of the five per-programme files the row came from',
    ngram String COMMENT 'the word or phrase, lower-cased by GDELT, words separated by single spaces; stored exactly as published',
    station LowCardinality(String) COMMENT 'channel as GDELT writes it in the rows (CNN, FOXNEWS, MSNBC, BBCNEWS, ...). One name per channel across its whole history: the archive recorded the East Coast feed of CNN, Fox News and MSNBC until May 2011 and the West Coast feed (CNNW, FOXNEWSW, MSNBCW) after, and both are written CNN, FOXNEWS, MSNBC here; gdelt_tv_shows.archive_station keeps the recording''s own name',
    time DateTime('UTC') COMMENT 'start of the ten-minute block, UTC. A programme running past midnight puts its late blocks on the next day',
    count UInt32 COMMENT 'times the n-gram occurs in the captions of this block of this programme',
    show LowCardinality(String) COMMENT 'programme title from the archive metadata; empty where the archive had none: all of 2009 and 40-50% of 2011-2012 on the days tested, almost never from 2013',
    show_offset Int32 COMMENT 'seconds from the programme''s scheduled start to the start of this block (from -599 up to about 100,000; negative when a programme starts a few minutes into a block). Stored instead of the start itself because it compresses to well under half the size, about a byte a row over the whole table',
    show_start DateTime('UTC') ALIAS time - toIntervalSecond(show_offset) COMMENT 'scheduled start of the programme, UTC, to the second, from the source file name. With station it identifies the programme: join gdelt_tv_shows on (station, show_start) for its archive identifier and length. An ALIAS, so SELECT * leaves it out; name it'
)
ENGINE = MergeTree
ORDER BY (n, ngram, station, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600
COMMENT 'GDELT Television News Ngram 2.0: per-programme, per-10-minute counts of 1- to 5-word phrases in US and international TV news captions (Internet Archive TV News Archive), 2009-06 to 2024-10';
