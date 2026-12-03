# Alexandria (https://alexandria.icams.rub.de), the DFT database of Schmidt, Marques and colleagues
# at Ruhr-Universität Bochum. License: CC BY 4.0 (the site's About page).
#
# The "complete database" downloads are bzip2'd JSON files, each one object
# {"entries": [ComputedStructureEntry, ...]} as pymatgen serialises it:
#
#   data/pbe/<release>/alexandria_NNNNN.json.bz2   3D, PBE: 58 files of ~62 MB, ~100 k entries each
#   data/pbe_2d/alexandria_2d_NNN.json.bz2         2D, PBE
#   data/pbe_1d/alexandria_1d_NNN.json.bz2         1D, PBE
#   data/pbesol/alexandria_ps_NNN.json.bz2         3D, PBEsol
#   data/scan/alexandria_scan_NNN.json.bz2         3D, SCAN
#
# The PBE 3D set is versioned by directory (2023.12.29, 2024.12.15, 2025.07.02, ...); the newest
# directory holding alexandria_*.json.bz2 files is the current release. The others are not.
#
# A file is one JSON object of ~315 MB once decompressed, so it is read whole with JSONAsString and
# split with JSONExtractArrayRaw - about 20 s and 2.6 GB of memory per file in clickhouse-local,
# and no Python. Measured on alexandria_00057: every site of every entry is a single element at
# occupancy 1, so species[i] is the element of site i; the loader counts the exceptions and fails
# on any.
#
# Not loaded: the geometry-optimisation trajectories (data/geo_opt_paths/, 136 GB of bzip2 - a
# separate machine-learning training set, every ionic step of every relaxation), the convex-hull-only
# files (a subset of these entries), phonons, and the older one-off datasets.

ALEX_BASE="${ALEX_BASE:-https://alexandria.icams.rub.de/data}"
ALEX_UA='ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)'

# alex_listing <dir under data/> -> "name<TAB>size<TAB>YYYY-MM-DD hh:mm" for every file (nginx autoindex)
alex_listing() {
    local html
    html="$(curl -fsS --retry 5 --retry-delay 10 --max-time 120 -A "$ALEX_UA" "$ALEX_BASE/$1/")" \
        || die "could not list $ALEX_BASE/$1/"
    python3 -I -c '
import re, sys, datetime
for m in re.finditer(r"<a href=\"([^\"/]+)\">[^<]*</a>\s+(\d\d-\w\w\w-\d{4} \d\d:\d\d)\s+(\d+)", sys.stdin.read()):
    t = datetime.datetime.strptime(m.group(2), "%d-%b-%Y %H:%M")
    print(m.group(1), m.group(3), t.strftime("%Y-%m-%d %H:%M:00"), sep="\t")
' <<<"$html"
}

# The newest PBE 3D release directory (a YYYY.MM.DD name holding alexandria_*.json.bz2).
alex_pbe_release() {
    local html d
    html="$(curl -fsS --retry 5 --retry-delay 10 --max-time 120 -A "$ALEX_UA" "$ALEX_BASE/pbe/")" \
        || die "could not list $ALEX_BASE/pbe/"
    for d in $(grep -oE 'href="[0-9]{4}\.[0-9]{2}\.[0-9]{2}/"' <<<"$html" | grep -oE '[0-9.]{10}' | sort -r); do
        if alex_listing "pbe/$d" | grep -q '^alexandria_[0-9]*\.json\.bz2'; then
            echo "$d"; return 0
        fi
    done
    die "no PBE release directory with alexandria_*.json.bz2 files under $ALEX_BASE/pbe/"
}

# alex_manifest <out> -> file<TAB>functional<TAB>dimensionality<TAB>size<TAB>modified, every file of the load
alex_manifest() {
    local out="$1" rel
    rel="$(alex_pbe_release)"
    log "PBE 3D release: $rel"
    : > "$out"
    local spec dir fn dim pat
    for spec in "pbe/$rel PBE 3 alexandria_[0-9]+" "pbe_2d PBE 2 alexandria_2d_[0-9]+" "pbe_1d PBE 1 alexandria_1d_[0-9]+" \
                "pbesol PBEsol 3 alexandria_ps_[0-9]+" "scan SCAN 3 alexandria_scan_[0-9]+"; do
        read -r dir fn dim pat <<<"$spec"
        alex_listing "$dir" | awk -F'\t' -v d="$dir" -v f="$fn" -v n="$dim" -v p="^${pat}\\\\.json\\\\.bz2$" \
            '$1 ~ p { print d "/" $1 "\t" f "\t" n "\t" $2 "\t" $3 }' >> "$out"
    done
    # A listing that comes back short is the silent failure here, so count against what the site
    # had on 2026-11-29: 58 + 2 + 1 + 5 + 5 files. Fewer means a broken listing, not a smaller
    # database; a new release with more files is fine.
    local n; n="$(grep -c . "$out")"
    [ "$n" -ge "${ALEX_MIN_FILES:-71}" ] || die "only $n files listed (expected at least ${ALEX_MIN_FILES:-71}); listing broken?"
    for spec in "PBE 3" "PBE 2" "PBE 1" "PBEsol 3" "SCAN 3"; do
        read -r fn dim <<<"$spec"
        awk -F'\t' -v f="$fn" -v n="$dim" '$2 == f && $3 == n' "$out" | grep -q . || die "no $fn ${dim}D files listed"
    done
    # Smoke tests only: ALEX_ONLY=<regex on the path> loads a few files into a scratch database.
    if [ -n "${ALEX_ONLY:-}" ]; then
        warn "ALEX_ONLY=$ALEX_ONLY: loading a subset - never set this for a real load"
        awk -F'\t' -v r="$ALEX_ONLY" '$1 ~ r' "$out" > "$out.only"
        mv "$out.only" "$out"
        grep -q . "$out" || die "ALEX_ONLY matched no file"
    fi
}

# BARE NaN AND Infinity ARE NOT JSON. The files are written by Python's json module, which emits
# them unquoted; one such token makes the whole 400 MB document invalid, and JSONExtractArrayRaw
# then returns nothing - so the first production run died on alexandria_00000 with "No data to
# insert" (one entry's stress tensor is all NaN). The five files of the smoke test had none. This
# quotes the bare tokens - only after `:`, `,` or `[`, so a string such as the formula "NaN"
# (sodium nitride) is untouched - and ClickHouse reads "NaN", "Infinity" and "-Infinity" back as
# the floats they are, where null would have become a silent 0. Built with printf so the
# backreferences reach ClickHouse as \1 and \2.
ALEX_NAN_FIX="$(printf "replaceRegexpAll(json, '([:,[] *)(-?(NaN|Infinity))', '%s1\"%s2\"')" '\\' '\\')"

# alex_insert <staging> <local file> <path> <functional> <dimensionality> <query id>
alex_insert() {
    local s="$1" f="$2" path="$3" fn="$4" dim="$5" qid="$6"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "
        SELECT * EXCEPT (sites) FROM (
        SELECT
            '$fn' AS functional,
            toUInt8($dim) AS dimensionality,
            JSONExtractString(e, 'data', 'mat_id') AS material_id,
            JSONExtractString(e, 'data', 'formula') AS formula,
            JSONExtract(e, 'data', 'elements', 'Array(String)') AS elements,
            toUInt8(length(elements)) AS nelements,
            toUInt32(JSONExtractUInt(e, 'data', 'nsites')) AS nsites,
            toUInt16(JSONExtractUInt(e, 'data', 'spg')) AS spacegroup,
            JSONExtractString(e, 'data', 'prototype_id') AS prototype_id,
            JSONExtract(e, 'structure', 'lattice', 'matrix', 'Array(Array(Float64))') AS lattice,
            JSONExtractFloat(e, 'structure', 'lattice', 'a') AS a,
            JSONExtractFloat(e, 'structure', 'lattice', 'b') AS b,
            JSONExtractFloat(e, 'structure', 'lattice', 'c') AS c,
            JSONExtractFloat(e, 'structure', 'lattice', 'alpha') AS alpha,
            JSONExtractFloat(e, 'structure', 'lattice', 'beta') AS beta,
            JSONExtractFloat(e, 'structure', 'lattice', 'gamma') AS gamma,
            JSONExtractFloat(e, 'structure', 'lattice', 'volume') AS volume,
            JSONExtract(e, 'structure', 'sites', 'Array(Tuple(species Array(Tuple(element String, occu Float64)), abc Array(Float64), properties Tuple(magmom Float64, charge Float64, forces Array(Float64))))') AS sites,
            arrayMap(x -> x.species[1].element, sites) AS species,
            arrayMap(x -> x.abc, sites) AS positions,
            arrayMap(x -> x.properties.magmom, sites) AS magmoms,
            arrayMap(x -> x.properties.charge, sites) AS charges,
            arrayMap(x -> x.properties.forces, sites) AS forces,
            JSONExtract(e, 'data', 'stress', 'Array(Array(Float64))') AS stress,
            JSONExtractFloat(e, 'energy') AS energy,
            JSONExtractFloat(e, 'data', 'energy_corrected') AS energy_corrected,
            JSONExtractFloat(e, 'correction') AS correction,
            energy / nsites AS energy_per_atom,
            JSONExtractFloat(e, 'data', 'e_form') AS formation_energy,
            JSONExtractFloat(e, 'data', 'e_above_hull') AS e_above_hull,
            JSONExtractFloat(e, 'data', 'e_phase_separation') AS e_phase_separation,
            splitByWhitespace(JSONExtractString(e, 'data', 'decomposition')) AS decomposition,
            JSONExtractFloat(e, 'data', 'band_gap_ind') AS band_gap,
            JSONExtractFloat(e, 'data', 'band_gap_dir') AS band_gap_direct,
            JSONExtractFloat(e, 'data', 'total_mag') AS total_magnetization,
            JSONExtractFloat(e, 'data', 'dos_ef') AS dos_ef,
            JSONExtractString(e, 'data', 'location') AS location,
            parseDateTime64BestEffortOrNull(JSONExtractString(e, 'data', 'run_timestamp', 'string'), 6) AS run_timestamp,
            '$path' AS file
        FROM (SELECT $ALEX_NAN_FIX AS doc FROM file('$f', JSONAsString))
        ARRAY JOIN JSONExtractArrayRaw(doc, 'entries') AS e
        -- The guard against silent garbage: a site with a mixed or partial occupancy, or an entry
        -- whose site list does not match its nsites, stops the load rather than becoming a row.
        -- An empty mat_id is not garbage: alexandria_2d_000 has one real 2D Rb calculation whose
        -- id is empty in the source (its run directory lacks the id too), kept as it is; the
        -- monitor bounds how many such entries there are.
        WHERE throwIf(
            length(sites) != nsites OR length(sites) = 0
                OR arrayExists(x -> length(x.species) != 1 OR x.species[1].occu != 1 OR length(x.abc) != 3, sites),
            'alexandria: an entry with partial occupancy, no sites or a wrong nsites') = 0
        )
        SETTINGS max_memory_usage = 8000000000" \
        || return 1
}

# alex_run [force]
# Rebuilds both tables from the current files when the listing differs from the ledger (or always,
# with force). The load goes into staging tables and is swapped in whole; a run that dies part-way
# resumes from the staging ledger, re-inserting only the files it has no ledger row for.
alex_run() {
    local force="${1:-0}" manifest="$WORK_DIR/manifest.tsv" s sf
    alex_manifest "$manifest"
    local total; total="$(grep -c . "$manifest")"
    if [ "$force" != 1 ] && table_exists alexandria_files; then
        local current
        current="$(ch_query "SELECT file, functional, dimensionality, size, modified FROM \`$DB\`.alexandria_files ORDER BY file FORMAT TSV")"
        if [ -n "$current" ] && [ "$current" = "$(LC_ALL=C sort "$manifest")" ]; then
            log "all $total files unchanged since the last load; nothing to do"
            return 0
        fi
    fi
    log "loading $total files"
    s=alexandria_staging; sf=alexandria_files_staging
    # A staging ledger whose files are not those of the current listing belongs to another release:
    # start over. Otherwise keep what it holds.
    if table_exists "$s" && table_exists "$sf"; then
        local stale
        stale="$(ch_query "SELECT count() FROM \`$DB\`.\`$sf\` WHERE (file, size, modified) NOT IN (
                    SELECT c1, toUInt64(c4), toDateTime(c5) FROM format(TSV, \$\$$(cat "$manifest")\$\$))")" \
            || die "could not compare the staging ledger with the listing"
        [ "$stale" = 0 ] || { warn "staging holds $stale file(s) of another release; starting over"; ch_query "DROP TABLE \`$DB\`.\`$s\` SYNC"; ch_query "DROP TABLE \`$DB\`.\`$sf\` SYNC"; }
    fi
    # And a file the staging ledger calls done must still have exactly its rows; if not, nothing in
    # staging can be trusted and the load starts over.
    if table_exists "$s" && table_exists "$sf"; then
        local bad
        bad="$(ch_query "SELECT count() FROM \`$DB\`.\`$sf\` AS f
                         LEFT JOIN (SELECT file, count() AS n FROM \`$DB\`.\`$s\` GROUP BY file) AS t USING (file)
                         WHERE f.entries != t.n")" || die "could not check the staging ledger"
        [ "$bad" = 0 ] || { warn "$bad file(s) in staging do not match their ledger rows; starting over"; ch_query "DROP TABLE \`$DB\`.\`$s\` SYNC"; ch_query "DROP TABLE \`$DB\`.\`$sf\` SYNC"; }
    fi
    # Both or neither: data without its ledger cannot be resumed, and a ledger without its data
    # would skip every file and then fail the reconciliation.
    if ! table_exists "$s" || ! table_exists "$sf"; then
        create_staging alexandria "$s" >/dev/null
        create_staging alexandria_files "$sf" >/dev/null
    fi
    # Merges stay off on staging for the whole load, so that the parts of an interrupted insert are
    # still its own when the next run drops them by query id (drop_parts_of); compact_staging merges
    # everything into one part before the swap.
    ch_query "SYSTEM STOP MERGES \`$DB\`.\`$s\`"

    local path fn dim size modified qid local_f n done_n=0 have suuid
    suuid="$(ch_query "SELECT uuid FROM system.tables WHERE database = '$DB' AND name = '$s'")"
    [ -n "$suuid" ] || die "could not read the UUID of $s"
    have="$(ch_query "SELECT file FROM \`$DB\`.\`$sf\`")"
    while IFS=$'\t' read -r path fn dim size modified; do
        if grep -qxF "$path" <<<"$have"; then done_n=$((done_n + 1)); continue; fi
        # A pure function of the staging table and the file, so a retry finds the parts of the
        # attempt before it. The table's UUID, not its name: part names restart at all_1_1_0 in a
        # new table, so a query id reused from an earlier staging table of the same name makes
        # drop_parts_of drop this table's parts by the old insert's names. It did, in the smoke
        # test: 129,042 of 159,880 staged rows gone and the reconciliation below caught it.
        qid="alexandria-$(echo -n "$suuid/$path/$size/$modified" | md5sum | cut -c1-16)"
        drop_parts_of "$s" "$qid"
        local_f="$WORK_DIR/dl/$(basename "$path")"
        fetch "$ALEX_BASE/$path" "$local_f" || die "download failed: $path"
        [ "$(stat -c %s "$local_f")" = "$size" ] || { rm -f "$local_f"; die "$path: downloaded $(stat -c %s "$local_f" 2>/dev/null) bytes, listing says $size"; }
        if ! alex_insert "$s" "$local_f" "$path" "$fn" "$dim" "$qid"; then
            drop_parts_of "$s" "$qid"
            die "insert failed: $path"
        fi
        # Counted in the staging table, not read from query_log: on the busy writer the log row was
        # not yet visible eight seconds after a 100,000-row insert finished (2026-11-30, file
        # 00016), inserted_rows answered 0, and a good insert was dropped. Every row carries its
        # file, and the staging table holds nothing else of this file, so this is exact.
        n="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\` WHERE file = '$path'")" \
            || { drop_parts_of "$s" "$qid"; die "$path: could not count what was staged"; }
        [ "${n:-0}" -gt 0 ] || { drop_parts_of "$s" "$qid"; die "$path: inserted no rows"; }
        ch_query "INSERT INTO \`$DB\`.\`$sf\` VALUES ('$path', '$fn', $dim, $size, '$modified', $n, now())"
        rm -f "$local_f"
        done_n=$((done_n + 1))
        log "$path: $n entries ($done_n/$total)"
    done < "$manifest"

    # Reconcile, measured independently: the staging table counted directly, against the sum of
    # what query_log said each insert wrote.
    local rows ledger files
    rows="$(table_rows "$s")"
    read -r files ledger < <(ch_query "SELECT count(), sum(entries) FROM \`$DB\`.\`$sf\`" --format TSV)
    [ "$files" = "$total" ] || die "staging ledger has $files of $total files"
    [ "$rows" = "$ledger" ] || die "staging holds $rows rows but the ledger says $ledger"
    local dups
    dups="$(ch_query "SELECT count() - uniqExact(functional, material_id) FROM \`$DB\`.\`$s\`")"
    [ "$dups" = 0 ] || die "staging holds $dups duplicate (functional, material_id) rows"
    replace_from_staging alexandria "$s"
    replace_from_staging alexandria_files "$sf"
    log "done: $rows entries from $total files"
}
