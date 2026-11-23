-- Every binary package in Arch Linux's official repositories: core, extra and multilib.
--
-- 15,782 packages, from the `.db` files pacman itself downloads. Arch is a rolling release
-- with no point versions, so this is simply "what Arch is, today".
--
-- `base` is the pkgbase - the source package a set of binaries is built from. `gcc`,
-- `gcc-libs` and `gcc-fortran` are three rows with one `base`, which is the unit Arch's
-- packaging repositories are organised by and the right thing to group on.
--
-- THERE IS NO PKGBUILD TEXT HERE and that is a deliberate, measured omission rather than an
-- oversight. Arch publishes no bulk source for its recipes; the only route is one request per
-- package to gitlab.archlinux.org, and four concurrent workers were answered with HTTP 429
-- within about three minutes. See the README. What is here needs four requests in total.
--
-- `installed_size` against `compressed_size` is the compression Arch gets on each package,
-- and is one of the few places you can see that per-package across a whole distribution.
ATTACH TABLE datasets.arch_packages UUID 'c48164bc-d94f-50e8-85c0-e1b0a6597072'
(
    name String,
    base String,
    version String,
    repo LowCardinality(String),
    arch LowCardinality(String),
    description String,
    url String,
    licenses Array(String),
    groups Array(String),
    depends Array(String),
    optdepends Array(String),
    makedepends Array(String),
    checkdepends Array(String),
    provides Array(String),
    conflicts Array(String),
    replaces Array(String),
    compressed_size UInt64,
    installed_size UInt64,
    build_date DateTime,
    packager String
)
ENGINE = MergeTree
ORDER BY (repo, name)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
