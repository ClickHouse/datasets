# DVF - French property sales, Etalab's geolocated edition.
#
# https://www.data.gouv.fr/datasets/demandes-de-valeurs-foncieres-geolocalisees  -  Licence Ouverte 2.0
#
# The files are found through the data.gouv.fr API, not a fixed path: each release is uploaded as
# new resources under static.data.gouv.fr/resources/<dataset>/<timestamp>/full-<period>.csv.gz,
# one per year or half-year (full-2021-s2, full-2022 ... full-2026-s1 on 2026-11-27, 610 MB
# gzipped, 20.1 M rows). files.data.gouv.fr/geo-dvf/latest/ is the PREVIOUS release, flagged
# for deletion at the end of November 2026, so it is not used.
#
# WHY THERE IS NO HISTORY BEFORE THE WINDOW. Article L112 A of the Livre des procédures fiscales
# has the tax administration publish the sales of the last five years, and every April and
# October the oldest half-year drops out. 2014-2020 were once published and are no longer on any
# official server (checked 2026-11-27: files.data.gouv.fr, both OVH buckets behind it, the old
# cadastre.data.gouv.fr/data/etalab-dvf path, Cerema's DVF+ - which follows the same window). The
# DGFiP's terms treat the rows as personal data whose reuse must not re-identify anyone, so they
# are not backfilled from unofficial copies. This loader MIRRORS the window: each new release
# replaces the table, and a half-year that leaves the source leaves the table.
#
# A release is an all-or-nothing replace through staging tables for dvf and dvf_files together,
# so there is no ledger-after-insert window: an interrupted run leaves only staging tables, which
# the next run drops.

DVF_DATASET_ID="${DVF_DATASET_ID:-5cc1b94a634f4165e96436c1}"
DVF_API="https://www.data.gouv.fr/api/1/datasets/$DVF_DATASET_ID/"

# The header every file must have, byte for byte. The files are read positionally (CSV, first
# line skipped) rather than by name, so a renamed or reordered column would otherwise load
# silently into the wrong field - checked before anything is read.
DVF_HEADER="id_mutation,date_mutation,numero_disposition,nature_mutation,valeur_fonciere,adresse_numero,adresse_suffixe,adresse_nom_voie,adresse_code_voie,code_postal,code_commune,nom_commune,code_departement,ancien_code_commune,ancien_nom_commune,id_parcelle,ancien_id_parcelle,numero_volume,lot1_numero,lot1_surface_carrez,lot2_numero,lot2_surface_carrez,lot3_numero,lot3_surface_carrez,lot4_numero,lot4_surface_carrez,lot5_numero,lot5_surface_carrez,nombre_lots,code_type_local,type_local,surface_reelle_bati,nombre_pieces_principales,code_nature_culture,nature_culture,code_nature_culture_speciale,nature_culture_speciale,surface_terrain,longitude,latitude"
DVF_STRUCTURE="$(tr ',' '\n' <<<"$DVF_HEADER" | sed 's/$/ String/' | paste -sd, -)"

# dvf_resources -> "url<TAB>bytes<TAB>last_modified" for every full-<period>.csv.gz resource
dvf_resources() {
    curl -fsS --max-time 120 "$DVF_API" | python3 -I -c '
import json, re, sys
d = json.load(sys.stdin)
for r in d["resources"]:
    if re.search(r"/full-\d{4}(-s[12])?\.csv\.gz$", r["url"]):
        print("\t".join([r["url"], str(r.get("filesize") or 0), (r.get("last_modified") or "")[:19]]))
'
}

dvf_select() {
    cat <<SQL
SELECT
    id_mutation,
    toDate(date_mutation) AS date_mutation,
    toUInt16(numero_disposition) AS numero_disposition,
    nature_mutation,
    toDecimal64OrNull(nullIf(valeur_fonciere, ''), 2) AS valeur_fonciere,
    toUInt32OrNull(adresse_numero) AS adresse_numero,
    adresse_suffixe, adresse_nom_voie, adresse_code_voie, code_postal, code_commune, nom_commune,
    code_departement, ancien_code_commune, ancien_nom_commune, id_parcelle, ancien_id_parcelle,
    numero_volume,
    lot1_numero, toDecimal32OrNull(nullIf(lot1_surface_carrez, ''), 2) AS lot1_surface_carrez,
    lot2_numero, toDecimal32OrNull(nullIf(lot2_surface_carrez, ''), 2) AS lot2_surface_carrez,
    lot3_numero, toDecimal32OrNull(nullIf(lot3_surface_carrez, ''), 2) AS lot3_surface_carrez,
    lot4_numero, toDecimal32OrNull(nullIf(lot4_surface_carrez, ''), 2) AS lot4_surface_carrez,
    lot5_numero, toDecimal32OrNull(nullIf(lot5_surface_carrez, ''), 2) AS lot5_surface_carrez,
    toUInt16(nombre_lots) AS nombre_lots,
    toUInt8OrNull(code_type_local) AS code_type_local,
    type_local,
    toUInt32OrNull(surface_reelle_bati) AS surface_reelle_bati,
    toUInt16OrNull(nombre_pieces_principales) AS nombre_pieces_principales,
    code_nature_culture, nature_culture, code_nature_culture_speciale, nature_culture_speciale,
    toUInt32OrNull(surface_terrain) AS surface_terrain,
    toFloat64OrNull(longitude) AS longitude,
    toFloat64OrNull(latitude) AS latitude,
    _file AS source_file
FROM file('$1/full-*.csv.gz', CSV, '$DVF_STRUCTURE')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}

# dvf_build [force] - rebuilds dvf and dvf_files if the published set of files differs from the
# one loaded (or always, with force).
dvf_build() {
    local force="${1:-}" res dir="$WORK_DIR/files" now n url bytes pub f hdr
    now="$(date -u '+%F %T')"
    res="$(dvf_resources)" || die "could not read the resource list from $DVF_API"
    n="$(grep -c . <<<"$res" || true)"
    # Five years in half-years and years is five to seven files. Fewer means the API answered
    # with something other than the release, and building from it would empty the table.
    [ "$n" -ge 5 ] || die "the API lists only $n geo-dvf file(s); refusing to rebuild from that"

    if [ "$force" != force ] && table_exists dvf_files; then
        local have want
        have="$(ch_query "SELECT url FROM \`$DB\`.dvf_files ORDER BY url")" || die "could not read dvf_files"
        want="$(cut -f1 <<<"$res" | LC_ALL=C sort)"   # byte order, as ClickHouse's ORDER BY
        if [ "$have" = "$want" ] && [ "$(table_rows dvf)" = "$(ch_query "SELECT sum(rows) FROM \`$DB\`.dvf_files")" ]; then
            log "the published files are the ones loaded ($n files); nothing to do"
            return 0
        fi
        log "the published set of files has changed; rebuilding"
    fi

    rm -rf "$dir"; mkdir -p "$dir"
    : > "$WORK_DIR/files.tsv"
    while IFS=$'\t' read -r url bytes pub; do
        f="$(basename "$url")"
        fetch "$url" "$dir/$f" || die "could not download $url"
        gzip -t "$dir/$f" || die "$f is not a valid gzip"
        hdr="$(ch_local --query "SELECT line FROM file('$dir/$f', LineAsString) LIMIT 1" --output-format TSVRaw)" \
            || die "could not read the header of $f"
        [ "$hdr" = "$DVF_HEADER" ] || die "$f: the header is not the geo-dvf header this loader reads positionally: $hdr"
        r2_upload "$dir/$f" "$(r2_raw_prefix "$(date -u +%Y-%m)/$f")" || warn "$f: raw mirror failed"
        printf '%s\t%s\t%s\t%s\n' "$f" "$url" "$(stat -c %s "$dir/$f")" "$pub" >> "$WORK_DIR/files.tsv"
    done <<<"$res"

    local s sf bad
    s="$(create_staging dvf)"
    ch_insert_local "$s" "$(dvf_select "$dir")" || die "the insert into $s failed"

    # The ledger counts each file on its own, independently of the insert above.
    sf="$(create_staging dvf_files)"
    ch_insert_local "$sf" "
        SELECT f.source_file, f.url, toUInt64(f.bytes) AS bytes,
               parseDateTimeBestEffortOrNull(f.published) AS published,
               c.rows, c.mutations, c.min_date, c.max_date, toDateTime('$now') AS loaded_at
        FROM file('$WORK_DIR/files.tsv', TSV, 'source_file String, url String, bytes String, published String') AS f
        LEFT JOIN
        (
            SELECT _file AS source_file, count() AS rows, uniqExact(id_mutation) AS mutations,
                   min(toDate(date_mutation)) AS min_date, max(toDate(date_mutation)) AS max_date
            FROM file('$dir/full-*.csv.gz', CSV, '$DVF_STRUCTURE')
            GROUP BY source_file
            SETTINGS input_format_csv_skip_first_lines = 1
        ) AS c USING source_file" || die "the insert into $sf failed"

    bad="$(ch_query "
        SELECT groupArray(source_file) FROM \`$DB\`.\`$sf\` AS f
        LEFT JOIN (SELECT source_file, count() AS n FROM \`$DB\`.\`$s\` GROUP BY source_file) AS t USING source_file
        WHERE f.rows = 0 OR f.rows != t.n")" || die "could not reconcile the staged rows with the files"
    [ "$bad" = "[]" ] || die "staged rows disagree with the files for $bad; not swapping"

    replace_from_staging dvf "$s"
    replace_from_staging dvf_files "$sf"
    rm -rf "$dir"
}
