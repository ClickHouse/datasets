-- One row per formula in homebrew/core, with what Homebrew knows about it and how often it
-- was installed.
--
-- 8,741 formulae. A formula is a RECIPE, not source: a Ruby file saying where the upstream
-- tarball lives, what it depends on, and how to build it. The code it builds is somebody
-- else's and is not here - look in `debian` or `pypi` for that. What is here is the build
-- instruction and, unusually for a package manager, the install counts.
--
-- `installs_*` and `installs_on_request_*` come from Homebrew's own opt-out analytics, which
-- it publishes in full at formulae.brew.sh. The difference between them is the interesting
-- one: `installs` counts every time a formula was installed, `installs_on_request` only the
-- times somebody asked for it by name. A formula with a million installs and ten thousand
-- on-request is a dependency; the reverse does not happen.
--
-- `build_errors_30d` is the count of failed source builds reported in the same way. Most
-- installs are bottles - Homebrew's prebuilt binaries - so a formula only gets built from
-- source when there is no bottle for the platform, which makes this a small number with a
-- long tail of the genuinely fragile.
--
-- `deprecated` and `disabled` are Homebrew's two-stage retirement: deprecated still installs
-- and warns, disabled refuses. `deprecation_reason` is a short tag like `repo_archived`.
ATTACH TABLE datasets.homebrew_formulae UUID '0b557846-1119-5799-8a8c-705e0eaf77c0'
(
    name String,
    tap LowCardinality(String),
    version String,
    revision UInt32,
    desc String,
    license String,
    homepage String,
    url String,
    dependencies Array(String),
    build_dependencies Array(String),
    test_dependencies Array(String),
    uses_from_macos Array(String),
    aliases Array(String),
    versioned_formulae Array(String),
    keg_only UInt8,
    deprecated UInt8,
    deprecation_reason String,
    disabled UInt8,
    ruby_source_path String,
    lines UInt32,
    installs_30d UInt64,
    installs_90d UInt64,
    installs_365d UInt64,
    installs_on_request_30d UInt64,
    installs_on_request_365d UInt64,
    build_errors_30d UInt64
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
