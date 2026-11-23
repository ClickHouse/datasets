# Gentoo: the whole portage tree, 19,474 packages of build recipes.
#
# One file does it: distfiles.gentoo.org/snapshots/gentoo-latest.tar.xz, 50 MB compressed and
# 248 MB out, holding 133,609 files. Gentoo publishes that snapshot daily precisely so that
# readers do not have to rsync the tree, so THIS DATASET NEVER TOUCHES THE RSYNC MIRRORS - one
# HTTP request a day against the distfiles CDN is the polite form and also the fast one.
#
# A recipe corpus, not a source corpus: an ebuild says where upstream's tarball lives and how
# to build it, and the code it builds is in `debian`, `pypi` and the rest of the collection.
#
# What is distinctive is the architecture keywords. Gentoo is maintained for sixteen
# architectures at once and marks every package version stable, testing or unsupported on each,
# which makes the tree a usable census of what still builds on what.

GENTOO_SNAPSHOT="${GENTOO_SNAPSHOT:-https://distfiles.gentoo.org/snapshots/gentoo-latest.tar.xz}"
GENTOO_UA="${GENTOO_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export GENTOO_UA

GENTOO_TABLES=(gentoo_packages gentoo_ebuilds gentoo_files gentoo_lines)

gentoo_run() {
    local work="$WORK_DIR/build" snap="$WORK_DIR/gentoo-latest.tar.xz" t n
    rm -rf "$work"; mkdir -p "$work"

    log "fetching the portage snapshot"
    curl -fsS --max-time 1800 -A "$GENTOO_UA" "$GENTOO_SNAPSHOT" -o "$snap" \
        || die "could not fetch $GENTOO_SNAPSHOT"
    log "snapshot is $(du -h "$snap" | cut -f1)"

    python3 -I "$DATASET_DIR/build.py" --snapshot "$snap" --out "$work" >&2 \
        || die "the build failed"
    rm -f "$snap"

    for t in packages ebuilds files lines; do
        [ -s "$work/$t.jsonl" ] || die "$t.jsonl is empty; refusing to load"
    done

    # Against the snapshot's own directory structure, not against the loader's output: every
    # category/package directory in the tree must have produced a package row. A tree that
    # unpacked half way would otherwise load as a smaller but perfectly consistent Gentoo.
    n="$(grep -c . "$work/packages.jsonl")"
    log "$n packages from $(grep -c . "$work/ebuilds.jsonl") ebuilds"
    [ "$n" -ge "${GENTOO_MIN_PACKAGES:-18000}" ] \
        || die "only $n packages; the snapshot looks short"

    local s_packages s_ebuilds s_files s_lines
    s_packages="$(create_staging gentoo_packages)"
    s_ebuilds="$(create_staging gentoo_ebuilds)"
    s_files="$(create_staging gentoo_files)"
    s_lines="$(create_staging gentoo_lines)"

    ch_insert_file "$s_packages" "$work/packages.jsonl" JSONEachRow
    ch_insert_file "$s_ebuilds" "$work/ebuilds.jsonl" JSONEachRow
    ch_insert_file "$s_files" "$work/files.jsonl" JSONEachRow
    ch_insert_file "$s_lines" "$work/lines.jsonl" JSONEachRow

    replace_from_staging gentoo_lines "$s_lines"
    replace_from_staging gentoo_files "$s_files"
    replace_from_staging gentoo_ebuilds "$s_ebuilds"
    replace_from_staging gentoo_packages "$s_packages"

    rm -rf "$work"
    log "loaded $(table_rows gentoo_packages) packages, $(table_rows gentoo_ebuilds) ebuilds, $(printf "%'d" "$(table_rows gentoo_lines)") lines"
}
