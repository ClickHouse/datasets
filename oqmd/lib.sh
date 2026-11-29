# OQMD, the Open Quantum Materials Database (Wolverton group, Northwestern): the full MySQL dump of
# the qmpy database, https://oqmd.org/download/ -> https://static.oqmd.org/static/downloads/
# qmdb__v<major>_<minor>__<MMYYYY>.sql.gz. Licence: CC BY 4.0 (the download page).
#
# No MySQL server is involved. The dump is read once, `split.awk` cuts it at mysqldump's
# "-- Table structure for table" comments into one zstd file per wanted table, and each file is read
# by ClickHouse's own MySQLDump input format, which parses the CREATE TABLE and the INSERTs and
# fills the columns by name. v1.8 (February 2026): 21 GB compressed, about 120 GB of SQL, of which
# 94 GB is the `dos` table (densities of states as serialised text) - not loaded - and the tables
# loaded here come to 2.6 GB of zstd. Splitting takes about 13 minutes; downloading about 12.
#
# The tables loaded are the science of the database, under their own names with an oqmd_ prefix;
# the Django/accounts/jobs tables, the *_element_set link tables (derivable), `sites` (the atoms
# again, by site) and `dos` are not. The `oqmd` table is then built from the split files in
# clickhouse-local - standard formation energy + entry + calculation + output structure + atoms -
# and inserted like the rest. Everything goes through staging tables and is swapped in together.

OQMD_DOWNLOAD_PAGE="${OQMD_DOWNLOAD_PAGE:-https://oqmd.org/download/}"
OQMD_UA='ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)'
OQMD_TABLES=(entries calculations formation_energies structures atoms compositions spacegroups elements
             prototypes expt_formation_energies reference_energies hubbards publications journals
             meta_data entries_meta_data)

# The newest dump linked from the download page (highest version), as its full URL.
oqmd_latest_url() {
    local html url
    html="$(curl -fsS --retry 6 --retry-delay 30 --retry-all-errors --max-time 120 -A "$OQMD_UA" "$OQMD_DOWNLOAD_PAGE")" \
        || die "could not read $OQMD_DOWNLOAD_PAGE"
    url="$(grep -oE 'https://static\.oqmd\.org/static/downloads/qmdb__v[0-9]+_[0-9]+__[0-9]{6}\.sql\.gz' <<<"$html" \
           | sort -u | sort -t_ -k4,4n -k5,5n | tail -1)"
    [ -n "$url" ] || die "no qmdb__v*.sql.gz link on $OQMD_DOWNLOAD_PAGE"
    echo "$url"
}

# oqmd_head <url> -> "size<TAB>etag<TAB>YYYY-MM-DD hh:mm:ss"
oqmd_head() {
    local h
    h="$(curl -fsSI --retry 5 --retry-delay 10 --max-time 60 -A "$OQMD_UA" "$1" | tr -d '\r')" || die "HEAD $1 failed"
    python3 -I -c '
import sys, email.utils
h = {}
for l in sys.stdin.read().splitlines():
    if ":" in l:
        k, v = l.split(":", 1); h[k.strip().lower()] = v.strip()
t = email.utils.parsedate_to_datetime(h["last-modified"])
print(h["content-length"], h.get("etag", "").strip("\""), t.strftime("%Y-%m-%d %H:%M:%S"), sep="\t")
' <<<"$h" || die "no size/date in the HEAD of $1"
}

# oqmd_table_structure <table> -> "name Type, ..." of a table on the writer, for file(..., MySQLDump, ...)
oqmd_table_structure() {
    ch_query "SELECT arrayStringConcat(groupArray(concat(char(96), name, char(96), ' ', type)), ', ')
              FROM (SELECT name, type FROM system.columns WHERE database = '$DB' AND table = '$1' ORDER BY position)"
}

# Smoke tests only: OQMD_SMOKE_LIMIT=N loads the first N rows of each table, and the oqmd table for
# the entries whose id is a multiple of 1000. OQMD_DUMP_FILE=<path> uses a dump already on disk.
oqmd_limit() { [ -z "${OQMD_SMOKE_LIMIT:-}" ] || echo "LIMIT $OQMD_SMOKE_LIMIT"; }

oqmd_run() {
    local force="${1:-0}" url release size etag modified
    url="$(oqmd_latest_url)"
    release="$(basename "$url")"
    IFS=$'\t' read -r size etag modified < <(oqmd_head "$url")
    log "latest release: $release ($size bytes, modified $modified)"
    if [ "$force" != 1 ] && table_exists oqmd_loads; then
        local have
        have="$(ch_query "SELECT DISTINCT release, size, etag, modified FROM \`$DB\`.oqmd_loads FORMAT TSV")"
        if [ "$have" = "$(printf '%s\t%s\t%s\t%s' "$release" "$size" "$etag" "$modified")" ]; then
            log "$release already loaded; nothing to do"
            return 0
        fi
    fi
    [ -z "${OQMD_SMOKE_LIMIT:-}" ] || warn "OQMD_SMOKE_LIMIT=$OQMD_SMOKE_LIMIT: loading a subset - never set this for a real load"

    local dump="${OQMD_DUMP_FILE:-$WORK_DIR/$release}" split="$WORK_DIR/split"
    if [ -z "${OQMD_DUMP_FILE:-}" ]; then
        # 21 GB; fetch skips it when the size already matches (a rerun after a failed load).
        fetch "$url" "$dump" || die "download failed: $url"
        [ "$(stat -c %s "$dump")" = "$size" ] || die "$release: have $(stat -c %s "$dump") bytes, the server says $size"
    fi
    # The split is reused by a rerun only if it was finished for this very dump.
    if [ "$(cat "$split/.done" 2>/dev/null)" != "$release $size" ]; then
        rm -rf "$split"; mkdir -p "$split"
        log "splitting $release into per-table files"
        pigz -dc "$dump" | awk -v dir="$split" -v keep="${OQMD_TABLES[*]}" -f "$DATASET_DIR/split.awk" \
            || die "splitting $release failed"
        local t
        for t in "${OQMD_TABLES[@]}"; do
            zstd -tq "$split/$t.sql.zst" || die "$t.sql.zst is damaged"
        done
        echo "$release $size" > "$split/.done"
    fi

    local -A ROWS
    local t s n src structure staged=()
    for t in "${OQMD_TABLES[@]}"; do
        s="$(create_staging "oqmd_$t")"
        staged+=("oqmd_$t")
        structure="$(oqmd_table_structure "$s")"
        [ -n "$structure" ] || die "no structure for $s"
        # Counted first, by the same reader, so that the insert can be checked against it.
        src="$(ch_local --query "SELECT count() FROM (SELECT 1 FROM file('$split/$t.sql.zst', MySQLDump, '$structure') $(oqmd_limit))
                                 SETTINGS input_format_mysql_dump_table_name = '$t'")" || die "could not read $t"
        ch_insert_local "$s" "
            SELECT * FROM file('$split/$t.sql.zst', MySQLDump, '$structure') $(oqmd_limit)
            SETTINGS input_format_mysql_dump_table_name = '$t'" || die "loading $t failed"
        n="$(table_rows "$s")"
        [ "$n" = "$src" ] || die "oqmd_$t: staged $n of $src rows"
        [ "$n" -gt 0 ] || die "oqmd_$t: the dump has no rows for it"
        ROWS[oqmd_$t]="$n"
        log "oqmd_$t: $n rows"
    done

    # The oqmd table, built where the files are rather than on the writer: the joins and the
    # per-structure atom arrays need a few GB that the shared writer is better off without.
    local so; so="$(create_staging oqmd)"
    local smoke_filter=1
    [ -z "${OQMD_SMOKE_LIMIT:-}" ] || smoke_filter="fe.entry_id % 1000 = 0"
    local v=""
    for t in formation_energies entries calculations structures atoms compositions; do
        v+="CREATE VIEW $t AS SELECT * FROM file('$split/$t.sql.zst', MySQLDump) SETTINGS input_format_mysql_dump_table_name = '$t';"
    done
    # ch_local runs in a throwaway --path, so these views go with it.
    ch_insert_local "$so" "$v
        WITH fe AS (SELECT entry_id, calculation_id, delta_e, stability FROM formation_energies
                    WHERE fit_id = 'standard')
        SELECT
            toUInt32(fe.entry_id) AS entry_id,
            toUInt32(fe.calculation_id) AS calculation_id,
            toUInt32(ifNull(c.output_id, 0)) AS structure_id,
            toUInt32(ifNull(e.duplicate_of_id, 0)) AS duplicate_of_id,
            ifNull(e.duplicate_of_id IS NOT NULL AND e.duplicate_of_id != e.id, 0) AS is_duplicate,
            ifNull(e.label, '') AS label,
            splitByChar('/', e.path)[5] AS source,
            ifNull(e.prototype_id, '') AS prototype,
            toUInt32(ifNull(e.reference_id, 0)) AS reference_id,
            ifNull(e.composition_id, '') AS composition,
            replaceAll(composition, ' ', '') AS formula,
            arraySort(arrayDistinct(species)) AS elements,
            toUInt8(length(elements)) AS nelements,
            toUInt32(ifNull(st.natoms, 0)) AS nsites,
            toUInt16(ifNull(st.spacegroup_id, 0)) AS spacegroup,
            [[st.x1, st.x2, st.x3], [st.y1, st.y2, st.y3], [st.z1, st.z2, st.z3]] AS lattice,
            toFloat64(ifNull(st.volume, 0)) AS volume,
            arrayMap(a -> a.2, at.atoms) AS species,
            arrayMap(a -> [a.3, a.4, a.5], at.atoms) AS positions,
            arrayMap(a -> if(a.6 IS NULL, [], [assumeNotNull(a.6), assumeNotNull(a.7), assumeNotNull(a.8)]), at.atoms) AS forces,
            arrayMap(a -> ifNull(a.9, 0), at.atoms) AS magmoms,
            arrayMap(a -> a.10, at.atoms) AS occupancies,
            [[st.sxx, st.sxy, st.szx], [st.sxy, st.syy, st.syz], [st.szx, st.syz, st.szz]] AS stress,
            ifNull(c.energy, nan) AS energy,
            ifNull(c.energy_pa, nan) AS energy_per_atom,
            ifNull(fe.delta_e, nan) AS formation_energy,
            ifNull(fe.stability, nan) AS stability,
            greatest(stability, 0) AS e_above_hull,
            c.band_gap AS band_gap,
            c.magmom AS magnetization,
            c.label AS calculation_label,
            ifNull(c.converged, 0) = 1 AS converged
        FROM fe
        INNER JOIN entries AS e ON e.id = fe.entry_id
        INNER JOIN (SELECT id, label, output_id, energy, energy_pa, magmom, band_gap, converged FROM calculations) AS c
            ON c.id = fe.calculation_id
        LEFT JOIN (SELECT id, natoms, spacegroup_id, volume, x1, x2, x3, y1, y2, y3, z1, z2, z3,
                          sxx, syy, szz, sxy, syz, szx FROM structures) AS st ON st.id = c.output_id
        LEFT JOIN (SELECT structure_id,
                          arraySort(a -> a.1, groupArray((id, assumeNotNull(element_id), x, y, z, fx, fy, fz, magmom, occupancy))) AS atoms
                   FROM atoms
                   WHERE structure_id IN (SELECT output_id FROM calculations WHERE id IN (
                                              SELECT calculation_id FROM formation_energies WHERE fit_id = 'standard'))
                   GROUP BY structure_id) AS at ON at.structure_id = c.output_id
        WHERE $smoke_filter
        SETTINGS join_use_nulls = 0, max_memory_usage = 40000000000" \
        --multiquery \
        || die "building the oqmd table failed"
    n="$(table_rows "$so")"
    src="$(ch_local --query "SELECT count() FROM file('$split/formation_energies.sql.zst', MySQLDump)
                             WHERE fit_id = 'standard' AND $(sed 's/fe\.//' <<<"$smoke_filter")
                             SETTINGS input_format_mysql_dump_table_name = 'formation_energies'")"
    [ "$n" = "$src" ] || die "oqmd: built $n rows from $src standard formation energies"
    ROWS[oqmd]="$n"
    log "oqmd: $n materials"

    local sl; sl="$(create_staging oqmd_loads)"
    for t in "${!ROWS[@]}"; do
        ch_query "INSERT INTO \`$DB\`.\`$sl\` VALUES ('$release', $size, '$etag', '$modified', '$t', ${ROWS[$t]}, now())"
    done
    for t in "${staged[@]}" oqmd; do
        replace_from_staging "$t" "${t}_staging"
    done
    replace_from_staging oqmd_loads "$sl"
    # The 21 GB dump and the split go; the next release is a new file anyway.
    [ -n "${OQMD_DUMP_FILE:-}" ] || rm -f "$dump"
    rm -rf "$split"
    log "done: $release"
}
