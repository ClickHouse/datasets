# PeeringDB, through CAIDA's daily archive of it: https://publicdata.caida.org/datasets/peeringdb-v2/
#
#   <year>/<month>/peeringdb_2_dump_<YYYY>_<MM>_<DD>.json      ~110 MB, one object, every table
#
# PeeringDB itself serves only the present; CAIDA has kept a dump a day since 2016, which turns the
# address book into a decade-long record of how interconnection actually changed. The live API is
# not used here - taking today from the same archive as every other day keeps one code path and one
# definition of a snapshot.
#
# `poc` is deliberately not loaded. It is PeeringDB's table of *people*: names, email addresses and
# phone numbers of named individuals at each network. It has no place in a public analytic copy,
# and the role contact fields on the facility and exchange records are dropped for the same reason.
# Everything kept here is about organisations, networks, exchanges and buildings.

PEERINGDB_BASE="${PEERINGDB_BASE:-https://publicdata.caida.org/datasets/peeringdb-v2}"
PEERINGDB_JOBS="${PEERINGDB_JOBS:-4}"
PEERINGDB_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 900 -L)

peeringdb_listing() {
    local url="$1"
    local cache="$STATE_DIR/listing-$(echo "$url" | tr -c 'a-zA-Z0-9' '-').html"
    if [ ! -s "$cache" ] || [ "$(( $(date +%s) - $(stat -c %Y "$cache") ))" -gt 86400 ]; then
        "${PEERINGDB_CURL[@]}" "$url" -o "$cache.tmp" 2>/dev/null || return 1
        mv "$cache.tmp" "$cache"
    fi
    cat "$cache"
}

# peeringdb_days - every daily dump in the archive, as YYYY-MM-DD, oldest first.
#
# The `|| true` is load-bearing. 2016 and part of 2017 hold the older `peeringdb_dump_*.sql` and
# `.sqlite` files rather than the v2 JSON, so the grep finds nothing for those months and exits 1 -
# and under `set -e` that aborts the whole function at the first empty month, which is how this
# silently reported "every dump is already loaded" with an empty table.
peeringdb_days() {
    local y m
    for y in $(peeringdb_listing "$PEERINGDB_BASE/" | grep -oE 'href="[0-9]{4}/"' | grep -oE '[0-9]{4}' | sort -u); do
        for m in $(peeringdb_listing "$PEERINGDB_BASE/$y/" | grep -oE 'href="[0-9]{2}/"' | grep -oE '[0-9]{2}' | sort -u); do
            peeringdb_listing "$PEERINGDB_BASE/$y/$m/" \
                | grep -oE 'peeringdb_2_dump_[0-9]{4}_[0-9]{2}_[0-9]{2}\.json' \
                | grep -oE '[0-9]{4}_[0-9]{2}_[0-9]{2}' | tr '_' '-' | sort -u || true
        done
    done
}

# The twelve entity loaders. Each reads the JSONL the splitter wrote and pulls fields out with
# JSONExtract rather than letting the format be inferred: PeeringDB has added columns every year,
# and an inferred structure would differ between 2016 and today, which is exactly the drift a
# ten-year table must not have.
#
# Every output column is aliased to its target name. ch_insert_local moves rows as FORMAT Native,
# which matches by *name*: an unaliased expression matches nothing and the insert lands no rows
# while exiting zero.
peeringdb_ts()  { printf "parseDateTimeBestEffortOrNull(JSONExtractString(line, '%s'))" "$1"; }
peeringdb_str() { printf "JSONExtractString(line, '%s') AS %s" "$1" "${2:-$1}"; }
peeringdb_u32() { printf "toUInt32(greatest(JSONExtractInt(line, '%s'), 0)) AS %s" "$1" "${2:-$1}"; }
peeringdb_bool(){ printf "JSONExtractBool(line, '%s') AS %s" "$1" "${2:-$1}"; }
# A latitude of 0 in PeeringDB means "not filled in", not the Gulf of Guinea.
peeringdb_geo() { printf "if(JSONExtractFloat(line, '%s') = 0, NULL, JSONExtractFloat(line, '%s')) AS %s" "$1" "$1" "${2:-$1}"; }

peeringdb_select() {
    local entity="$1" dir="$2" date="$3" cols
    case "$entity" in
      net) cols="
        $(peeringdb_u32 asn), toDate('$date') AS snapshot_date, $(peeringdb_u32 id), $(peeringdb_u32 org_id),
        $(peeringdb_str name), $(peeringdb_str name_long), $(peeringdb_str aka), $(peeringdb_str website),
        $(peeringdb_str irr_as_set), $(peeringdb_str looking_glass), $(peeringdb_str route_server),
        $(peeringdb_str info_type), JSONExtract(line, 'info_types', 'Array(String)') AS info_types,
        $(peeringdb_str info_scope), $(peeringdb_str info_traffic), $(peeringdb_str info_ratio),
        $(peeringdb_u32 info_prefixes4), $(peeringdb_u32 info_prefixes6),
        $(peeringdb_bool info_unicast), $(peeringdb_bool info_multicast), $(peeringdb_bool info_ipv6),
        $(peeringdb_bool info_never_via_route_servers),
        $(peeringdb_str policy_general), $(peeringdb_str policy_locations), $(peeringdb_bool policy_ratio),
        $(peeringdb_str policy_contracts), $(peeringdb_str policy_url),
        $(peeringdb_u32 fac_count), $(peeringdb_u32 ix_count), $(peeringdb_str rir_status),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
      org) cols="
        $(peeringdb_u32 id), toDate('$date') AS snapshot_date,
        $(peeringdb_str name), $(peeringdb_str name_long), $(peeringdb_str aka), $(peeringdb_str website),
        $(peeringdb_str city), $(peeringdb_str state), $(peeringdb_str zipcode), $(peeringdb_str country),
        $(peeringdb_geo latitude), $(peeringdb_geo longitude),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
      fac) cols="
        $(peeringdb_u32 id), toDate('$date') AS snapshot_date, $(peeringdb_u32 org_id),
        $(peeringdb_str name), $(peeringdb_str name_long), $(peeringdb_str aka), $(peeringdb_str website),
        $(peeringdb_str city), $(peeringdb_str state), $(peeringdb_str zipcode), $(peeringdb_str country),
        $(peeringdb_str region_continent), $(peeringdb_geo latitude), $(peeringdb_geo longitude),
        $(peeringdb_str clli), $(peeringdb_str npanxx), $(peeringdb_str rencode), $(peeringdb_u32 campus_id),
        $(peeringdb_u32 net_count), $(peeringdb_u32 ix_count), $(peeringdb_u32 carrier_count),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
      ix) cols="
        $(peeringdb_u32 id), toDate('$date') AS snapshot_date, $(peeringdb_u32 org_id),
        $(peeringdb_str name), $(peeringdb_str name_long), $(peeringdb_str aka), $(peeringdb_str website),
        $(peeringdb_str city), $(peeringdb_str country), $(peeringdb_str region_continent),
        $(peeringdb_str media), $(peeringdb_str service_level), $(peeringdb_str terms),
        $(peeringdb_bool proto_unicast), $(peeringdb_bool proto_multicast), $(peeringdb_bool proto_ipv6),
        $(peeringdb_u32 net_count), $(peeringdb_u32 fac_count), $(peeringdb_u32 ixf_net_count),
        $(peeringdb_ts ixf_last_import) AS ixf_last_import, $(peeringdb_str url_stats),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
      ixlan) cols="
        $(peeringdb_u32 id), toDate('$date') AS snapshot_date, $(peeringdb_u32 ix_id),
        $(peeringdb_str name), $(peeringdb_str descr), $(peeringdb_u32 mtu), $(peeringdb_bool dot1q_support),
        $(peeringdb_u32 rs_asn), $(peeringdb_bool ixf_ixp_import_enabled),
        $(peeringdb_str ixf_ixp_member_list_url),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
      ixpfx) cols="
        $(peeringdb_u32 id), toDate('$date') AS snapshot_date, $(peeringdb_u32 ixlan_id),
        JSONExtractString(line, 'prefix') AS prefix,
        toIPv6(if(position(splitByChar('/', prefix)[1], ':') > 0, splitByChar('/', prefix)[1],
                  '::ffff:' || splitByChar('/', prefix)[1])) AS prefix_ip,
        toUInt8OrZero(splitByChar('/', prefix)[2]) AS prefix_length,
        $(peeringdb_str protocol), $(peeringdb_bool in_dfz),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
      netixlan) cols="
        $(peeringdb_u32 asn), $(peeringdb_u32 ix_id), toDate('$date') AS snapshot_date,
        $(peeringdb_u32 id), $(peeringdb_u32 net_id), $(peeringdb_u32 ixlan_id), $(peeringdb_str name),
        $(peeringdb_str ipaddr4), $(peeringdb_str ipaddr6), $(peeringdb_u32 speed),
        $(peeringdb_bool is_rs_peer), $(peeringdb_bool operational), $(peeringdb_bool bfd_support),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
      netfac) cols="
        $(peeringdb_u32 net_id), $(peeringdb_u32 fac_id), toDate('$date') AS snapshot_date,
        $(peeringdb_u32 id), $(peeringdb_u32 local_asn), $(peeringdb_str name), $(peeringdb_str city),
        $(peeringdb_str country),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
      ixfac) cols="
        $(peeringdb_u32 ix_id), $(peeringdb_u32 fac_id), toDate('$date') AS snapshot_date,
        $(peeringdb_u32 id), $(peeringdb_str name), $(peeringdb_str city), $(peeringdb_str country),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
      carrier) cols="
        $(peeringdb_u32 id), toDate('$date') AS snapshot_date, $(peeringdb_u32 org_id),
        $(peeringdb_str name), $(peeringdb_str name_long), $(peeringdb_str aka), $(peeringdb_str website),
        $(peeringdb_u32 fac_count),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
      carrierfac) cols="
        $(peeringdb_u32 carrier_id), $(peeringdb_u32 fac_id), toDate('$date') AS snapshot_date,
        $(peeringdb_u32 id), $(peeringdb_str name),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
      campus) cols="
        $(peeringdb_u32 id), toDate('$date') AS snapshot_date, $(peeringdb_u32 org_id),
        $(peeringdb_str name), $(peeringdb_str name_long), $(peeringdb_str aka), $(peeringdb_str website),
        $(peeringdb_str city), $(peeringdb_str state), $(peeringdb_str zipcode), $(peeringdb_str country),
        $(peeringdb_str status), $(peeringdb_ts created) AS created, $(peeringdb_ts updated) AS updated" ;;
    esac
    printf "SELECT %s FROM file('%s/%s.jsonl', LineAsString)" "$cols" "$dir" "$entity"
}

peeringdb_table_of() {
    case "$1" in
        net) echo peeringdb_networks ;;        org) echo peeringdb_organizations ;;
        fac) echo peeringdb_facilities ;;      ix) echo peeringdb_ixps ;;
        ixlan) echo peeringdb_ixlans ;;        ixpfx) echo peeringdb_ix_prefixes ;;
        netixlan) echo peeringdb_net_ixlans ;; netfac) echo peeringdb_net_facilities ;;
        ixfac) echo peeringdb_ix_facilities ;; carrier) echo peeringdb_carriers ;;
        carrierfac) echo peeringdb_carrier_facilities ;; campus) echo peeringdb_campuses ;;
    esac
}

PEERINGDB_ENTITIES="net org fac ix ixlan ixpfx netixlan netfac ixfac carrier carrierfac campus"

# peeringdb_load_unit <YYYY-MM-DD>
peeringdb_load_unit() {
    local date="$1"
    local y="${date:0:4}" m="${date:5:2}" d="${date:8:2}"
    local key="$y/$m/peeringdb_2_dump_${y}_${m}_${d}.json"
    local dir="$WORK_DIR/$date"
    local total=0 entity table qid rows
    # The query ids are kept so that a failure part-way through can undo the entities that already
    # landed, and they are a pure function of the day so that a *previous* run's parts can be
    # dropped too. They used to carry the clock, which made them unrepeatable: the ledger row is
    # written after the last entity, so a run that lost the writer in that gap left a day fully
    # loaded, unrecorded and therefore still pending - and the next run had no way to name what
    # the last one wrote. Four days of December 2019 are in these tables exactly twice for that
    # reason, 155,449 rows.
    local -a done_qids=() done_tables=()
    rm -rf "$dir"; mkdir -p "$dir"

    if ! "${PEERINGDB_CURL[@]}" "$PEERINGDB_BASE/$key" -o "$dir/dump.json" 2>/dev/null; then
        warn "$date: dump not fetched"; rm -rf "$dir"; return 1
    fi
    if ! python3 "$DATASET_DIR/split.py" "$dir/dump.json" "$dir" >/dev/null 2>&1; then
        warn "$date: dump could not be split (truncated or not JSON)"; rm -rf "$dir"; return 1
    fi
    rm -f "$dir/dump.json"

    for entity in $PEERINGDB_ENTITIES; do
        table="$(peeringdb_table_of "$entity")"
        [ -s "$dir/$entity.jsonl" ] || continue
        qid="pdb-$entity-$date"
        # Whatever an earlier attempt at this entity-day left behind, before writing it again.
        # Cheap and precise while those parts are still their own; a day old enough to have
        # merged into its neighbours needs the hand repair the four days of 2019 got, because
        # snapshot_date does not lead any of these sort keys and a delete by day would read
        # the whole table.
        drop_parts_of "$table" "$qid" 2>/dev/null || true
        if ! INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$(peeringdb_select "$entity" "$dir" "$date")"; then
            warn "$date: $entity failed"
            # Undo this day entirely rather than leave it half there: the ledger has no row yet,
            # so a retry would insert the entities that did land a second time.
            drop_parts_of "$table" "$qid"
            local i
            for i in "${!done_qids[@]}"; do
                drop_parts_of "${done_tables[$i]}" "${done_qids[$i]}"
            done
            rm -rf "$dir"; return 1
        fi
        done_qids+=("$qid"); done_tables+=("$table")
        rows="$(inserted_rows "$qid")"
        total=$((total + rows))
    done

    ch_query "INSERT INTO \`$DB\`.peeringdb_files (snapshot_date, key, rows_loaded)
              VALUES ('$date', '$key', $total)" >/dev/null
    rm -rf "$dir"
    log "$date: $(printf "%'d" "$total") rows"
}
