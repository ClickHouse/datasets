-- Homebrew's published analytics, long form: every category over every window.
--
-- Homebrew collects anonymous, opt-out usage data and publishes all of it at
-- formulae.brew.sh/api/analytics. This is that, unflattened - one row per (category, window,
-- item) - because the per-formula columns in `homebrew_formulae` are only the install counts
-- and only some of the windows.
--
-- `category` is one of:
--
--   `install`             every installation of a formula, dependency or not
--   `install_on_request`  only the ones somebody asked for by name
--   `cask_install`        installations of a cask
--   `build_error`         source builds that failed
--   `os_versions`         which macOS (and Linux) versions the installs came from
--
-- `item` is whatever the category counts: for the install categories it is the formula name
-- AS INVOKED, so `python@3.12` and `python@3.12 --HEAD` are separate rows, and summing by
-- formula means splitting on the first space. For `os_versions` it is a version string.
--
-- `window_days` is 30, 90 or 365, and the windows OVERLAP - 365d includes the 30d. They are
-- separate published series, not buckets, so do not add them together.
--
-- This is a snapshot, replaced on every load, not a history: Homebrew publishes the trailing
-- window and not the days inside it. `start_date` and `end_date` say which window a row is
-- from, so successive loads can be distinguished if they are ever kept.
ATTACH TABLE datasets.homebrew_analytics UUID 'ed0e9fbe-f70f-59de-8800-2a7720061f9e'
(
    category LowCardinality(String),
    window_days UInt16,
    start_date Date,
    end_date Date,
    item String,
    count UInt64,
    percent Float32,
    rank UInt32
)
ENGINE = MergeTree
ORDER BY (category, window_days, item)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
