-- The Arch User Repository: 126,002 packages nobody vetted.
--
-- The AUR is where Arch puts everything that is not in the official repositories - which is
-- most software. Anybody can upload; nothing is reviewed; a package is a recipe that builds
-- on the user's own machine. That makes it one of the largest community package collections
-- in existence and also the least curated, and both facts are visible in the columns here.
--
-- `votes` and `popularity` are the AUR's own. `votes` is cumulative since the package was
-- submitted and never decays, so it rewards age. `popularity` is a decaying score over recent
-- votes and installs, so it rewards being used NOW. Sorting by one and then the other
-- separates the packages people still run from the ones that were popular in 2014.
--
-- `out_of_date` is a flag any user can set, as a unix timestamp of when it was raised; zero
-- means nobody has. A package with an old `out_of_date` and no `last_modified` since is
-- abandoned in the open.
--
-- `maintainer` is empty for orphaned packages - the AUR's equivalent of Gentoo's
-- maintainer-needed, and considerably more common.
--
-- No PKGBUILD text: there is no bulk source, and 126,002 requests to a volunteer-run service
-- to collect recipes is not a reasonable thing to do. This metadata IS published in bulk, as
-- a single 15 MB file, and is here in full.
ATTACH TABLE datasets.arch_aur UUID '0db137a3-1e3f-5594-8745-83fbeff7bd9e'
(
    name String,
    base String,
    version String,
    description String,
    url String,
    licenses Array(String),
    keywords Array(String),
    depends Array(String),
    make_depends Array(String),
    maintainer String,
    submitter String,
    votes UInt32,
    popularity Float32,
    out_of_date DateTime,
    first_submitted DateTime,
    last_modified DateTime
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
