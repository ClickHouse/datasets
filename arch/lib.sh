# Arch Linux: 15,782 official packages and 126,002 AUR packages, as metadata.
#
# FOUR REQUESTS, AND NONE OF THEM TO gitlab.archlinux.org:
#
#   geo.mirror.pkgbuild.com/{core,extra,multilib}/os/x86_64/<repo>.db
#   aur.archlinux.org/packages-meta-ext-v1.json.gz                      15 MB
#
# THIS DATASET HAS NO RECIPE TEXT, unlike `gentoo` and `homebrew`, and the reason is measured
# rather than assumed. Arch publishes no bulk source for PKGBUILDs. The only route is one
# request per package: 126,002 for the AUR, which is not a reasonable thing to ask of a
# volunteer-run service, and 12,580 for the official repositories against the Arch team's
# self-hosted GitLab - which looked proportionate and is not. Four concurrent workers were
# answered with HTTP 429 inside three minutes on 2026-11-23, and the limit was still in force
# twenty seconds after the run stopped.
#
# ARCH_PKGBUILDS=1 makes build.py collect them anyway, serially, ARCH_DELAY seconds apart
# (default 1.0, about three and a half hours for one pass). Nothing loads them yet: there are
# no arch_files / arch_lines tables, because a defined-but-empty table is its own problem.
# Adding them is the follow-up, and the `state` repo's per-pkgbase commit hash is what would
# make it incremental.

ARCH_MIRROR="${ARCH_MIRROR:-https://geo.mirror.pkgbuild.com}"
ARCH_AUR_META="${ARCH_AUR_META:-https://aur.archlinux.org/packages-meta-ext-v1.json.gz}"
ARCH_UA="${ARCH_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export ARCH_MIRROR ARCH_AUR_META ARCH_UA

ARCH_TABLES=(arch_packages arch_aur)

arch_run() {
    local work="$WORK_DIR/build" n_pkg n_aur
    rm -rf "$work"; mkdir -p "$work"

    log "reading the package databases and the AUR export"
    python3 -I "$DATASET_DIR/build.py" --out "$work" >&2 || die "the build failed"

    n_pkg="$(grep -c . "$work/packages.jsonl" || true)"
    n_aur="$(grep -c . "$work/aur.jsonl" || true)"
    [ "${n_pkg:-0}" -ge "${ARCH_MIN_PACKAGES:-14000}" ] \
        || die "only $n_pkg official packages; the databases look short"
    [ "${n_aur:-0}" -ge "${ARCH_MIN_AUR:-100000}" ] \
        || die "only $n_aur AUR packages; the export looks short"
    log "$n_pkg official packages, $n_aur AUR packages"

    local s_packages s_aur
    s_packages="$(create_staging arch_packages)"
    s_aur="$(create_staging arch_aur)"
    ch_insert_file "$s_packages" "$work/packages.jsonl" JSONEachRow
    ch_insert_file "$s_aur" "$work/aur.jsonl" JSONEachRow
    replace_from_staging arch_packages "$s_packages"
    replace_from_staging arch_aur "$s_aur"

    rm -rf "$work"
    log "loaded $(table_rows arch_packages) official packages and $(table_rows arch_aur) AUR packages"
}
