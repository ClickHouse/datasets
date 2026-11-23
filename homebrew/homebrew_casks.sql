-- One row per cask in homebrew/cask: the macOS applications Homebrew installs as binaries.
--
-- 7,847 casks. A cask is not a build recipe - there is nothing to compile. It is a pointer to
-- a vendor's .dmg or .pkg and a description of what to move where, which makes
-- homebrew/cask an unusually complete index of Mac desktop software, with install counts.
--
-- `name` is an array because a cask can be known by several display names - localised titles,
-- or an app that was renamed. `token` is the single stable identifier `brew install` takes.
--
-- There is no on-request split here: a cask is always installed because somebody asked for it.
ATTACH TABLE datasets.homebrew_casks UUID 'b4b9e052-3f6b-59f9-9b08-e642697f400c'
(
    token String,
    tap LowCardinality(String),
    name Array(String),
    version String,
    desc String,
    homepage String,
    url String,
    depends_on_macos Array(String),
    depends_on_cask Array(String),
    depends_on_formula Array(String),
    auto_updates UInt8,
    deprecated UInt8,
    deprecation_reason String,
    disabled UInt8,
    ruby_source_path String,
    lines UInt32,
    installs_30d UInt64,
    installs_90d UInt64,
    installs_365d UInt64
)
ENGINE = MergeTree
ORDER BY token
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
