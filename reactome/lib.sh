# Reactome: pathways, their hierarchy, and what takes part in them, from
# https://reactome.org/download/current/ (headerless TSVs). Licence: CC0 - "All data in the Reactome
# database and files derived from that data are licensed under the Creative Commons Public Domain
# Dedication (CC0)" (reactome.org/license). Quarterly releases; the release number comes from the
# content service. Every table is replaced.
#
# Not loaded: the _PE_ variants of the mappings (the same mappings with Reactome physical-entity ids
# added), complex participants, IntAct interactions, reaction PMIDs, OMIM and GO cross-mappings.

source "$REPO_ROOT/lib/bio/tools.sh"

RE_BASE="${RE_BASE:-https://reactome.org/download/current}"

re_get() { curl -fsSL -A "$BIO_UA" "$RE_BASE/$1" -o "$WORK_DIR/$1" || die "could not fetch $1"; grep -c . "$WORK_DIR/$1" || true; }

re_run() {
    local release s n src total=0 src_db level suffix f
    release="$(curl -fsS -A "$BIO_UA" https://reactome.org/ContentService/data/database/version | tr -dc 0-9)"
    [ -n "$release" ] || die "could not read the Reactome release"
    if [ "${RE_FORCE:-0}" != 1 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.reactome_pathways WHERE release = $release")" != 0 ]; then
        log "Reactome $release is already loaded"; return 0
    fi

    src="$(re_get ReactomePathways.txt)"
    s="$(create_staging reactome_pathways)"
    ch_insert_local "$s" "SELECT c1 AS pathway_id, c2 AS name, c3 AS species, toUInt16($release) AS release
                          FROM file('$WORK_DIR/ReactomePathways.txt', TSVRaw, 'c1 String, c2 String, c3 String')" || die "pathways failed"
    n="$(table_rows "$s")"; [ "$n" = "$src" ] || die "reactome_pathways: $n of $src"
    replace_from_staging reactome_pathways "$s"

    src="$(re_get ReactomePathwaysRelation.txt)"
    s="$(create_staging reactome_hierarchy)"
    ch_insert_local "$s" "SELECT c1 AS parent, c2 AS child FROM file('$WORK_DIR/ReactomePathwaysRelation.txt', TSVRaw, 'c1 String, c2 String')" || die "hierarchy failed"
    n="$(table_rows "$s")"; [ "$n" = "$src" ] || die "reactome_hierarchy: $n of $src"
    replace_from_staging reactome_hierarchy "$s"

    s="$(create_staging reactome_mappings)"
    for src_db in UniProt Ensembl NCBI ChEBI GtoP; do
        for level in lowest all_levels reaction; do
            case "$level" in lowest) suffix="2Reactome.txt" ;; all_levels) suffix="2Reactome_All_Levels.txt" ;; reaction) suffix="2ReactomeReactions.txt" ;; esac
            f="$src_db$suffix"
            src="$(re_get "$f")"
            ch_insert_local "$s" "SELECT '$src_db' AS source, '$level' AS level, c1 AS identifier, c2 AS target_id, c4 AS target_name, c5 AS evidence, c6 AS species
                                  FROM file('$WORK_DIR/$f', TSVRaw, 'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String')" || die "$f failed"
            total=$((total + src))
            rm -f "$WORK_DIR/$f"
        done
    done
    n="$(table_rows "$s")"; [ "$n" = "$total" ] || die "reactome_mappings: $n of $total"
    replace_from_staging reactome_mappings "$s"
    log "done: Reactome $release, $n mappings"
}
