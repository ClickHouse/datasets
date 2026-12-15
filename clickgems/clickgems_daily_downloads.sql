-- RubyGems.org's own download counter for each gem, once a day from 2013-06-27 to 2025-06-04: the
-- number on a gem's page, which counts every download since 2009 and is kept by RubyGems.org itself
-- rather than derived from CDN logs. Copied from ClickGems' `rubygems.daily_downloads`, which is no
-- longer fed.
--
-- total_downloads is the counter at the start of the day and daily_downloads what it rose by that
-- day, so the next day's total_downloads is this row's sum: rake reads 30,975,528 on 2013-06-28
-- after 0 + 30,975,528 on the first row. The first row of each gem carries its whole history to
-- that day in daily_downloads.
--
-- It goes four years further back than clickgems_downloads, and it is an independent count of the
-- same thing: compare the two for 2017-06 onwards before trusting either.
ATTACH TABLE datasets.clickgems_daily_downloads UUID '499f5a14-afe3-5920-91b7-3e532160d90a'
(
    date Date,
    gem String,
    total_downloads UInt64,
    daily_downloads UInt32
)
ENGINE = MergeTree
ORDER BY (gem, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
