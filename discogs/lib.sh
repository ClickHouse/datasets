# Discogs monthly data dumps: https://data.discogs.com/ - artists, labels, masters and releases as
# one large XML document each, published on the first of the month, CC0.
#
# The S3 bucket the dumps used to be served from stopped answering in 2026; data.discogs.com is the
# way in now, and it takes the key as a query parameter rather than a path.
DISCOGS_INDEX="https://data.discogs.com/?prefix=data%2F"
DISCOGS_PARTS=(artists labels masters releases)

# DISCOGS_PARTS_WANTED restricts a run to the parts named, for reloading one on its own.
# 'releases' always brings the tracklists with it - they come out of the same pass.
discogs_wanted() {
    local p="$1"
    [ -z "${DISCOGS_PARTS_WANTED:-}" ] && return 0
    [[ " $DISCOGS_PARTS_WANTED " == *" $p "* ]]
}

discogs_url() {   # discogs_url <YYYYMMDD> <part>
    printf 'https://data.discogs.com/?download=data%%2F%s%%2Fdiscogs_%s_%s.xml.gz' \
        "${1:0:4}" "$1" "$2"
}

# discogs_latest: the newest dump date that has all four files, as YYYYMMDD. The index is HTML; the
# file names in it are the only structured thing about it.
discogs_latest() {
    local year next
    year="$(date -u +%Y)"
    for year in "$year" "$((year - 1))"; do
        # Cloudflare answers 429 to a burst, and the index is the first thing every run asks for.
        next="$(curl -fsSL --max-time 300 --retry 5 --retry-delay 60 --retry-all-errors \
            "$DISCOGS_INDEX$year%2F" \
            | grep -oE 'discogs_[0-9]{8}_releases\.xml\.gz' \
            | grep -oE '[0-9]{8}' | sort -u | tail -1)"
        [ -z "$next" ] || { echo "$next"; return 0; }
    done
    return 1
}

# discogs_fetch <dump date> <part> <file> - downloads one file and checks it against the SHA-256
# the dump publishes.
#
# The download used to be piped straight into the converter. Cloudflare resets long transfers
# ("HTTP/2 stream 1 was not closed cleanly"), and curl's retry then starts again from byte zero
# into a pipe that already holds the first half, so the converter met garbage in the middle of
# releases.xml. The dumps of 2026-11 and 2026-12 both failed that way. On disk it can resume.
discogs_fetch() {
    local date="$1" part="$2" file="$3" url want attempt
    local name="discogs_${date}_${part}.xml.gz"
    url="$(discogs_url "$date" "$part")"
    want="$(curl -fsSL --max-time 300 --retry 5 --retry-delay 60 --retry-all-errors \
        "https://data.discogs.com/?download=data%2F${date:0:4}%2Fdiscogs_${date}_CHECKSUM.txt" \
        | awk -v n="$name" '$2 == n || $2 == "*" n {print $1}')"
    [[ "$want" =~ ^[0-9a-f]{64}$ ]] || die "$name: no checksum published for it"
    # A file left complete by an earlier run would answer 416 to the resume below.
    if [ -s "$file" ] && [ "$(sha256sum "$file" | cut -d' ' -f1)" = "$want" ]; then return 0; fi
    for attempt in $(seq 1 30); do
        if curl -fsSL --http1.1 --connect-timeout 30 --speed-limit 10000 --speed-time 120 \
                --max-time 21600 --continue-at - --output "$file" "$url"; then
            [ "$(sha256sum "$file" | cut -d' ' -f1)" = "$want" ] && return 0
            warn "$name: the checksum does not match; starting over"
            rm -f "$file"
        else
            warn "$name: attempt $attempt stopped at $(stat -c %s "$file" 2>/dev/null || echo 0) bytes; resuming"
        fi
        sleep 60
    done
    die "$name: could not be downloaded"
}

# discogs_load_part <dump date> <part> <target table> [extra converter arguments]
# The gzip is on disk; the XML inside it (over 100 GB for releases) never is.
discogs_load_part() {
    local date="$1" part="$2" target="$3"; shift 3
    local file="$WORK_DIR/discogs_${date}_${part}.xml.gz"
    log "downloading $part"
    discogs_fetch "$date" "$part" "$file"
    local s; s="$(create_staging "$target")"
    log "converting and loading $part"
    # The converter writes each nested list as a JSON array rather than an object, which is half the
    # bytes over 100 GB of releases; hence input_format_json_named_tuples_as_objects = 0 below.
    gzip -dc "$file" \
        | python3 "$DATASET_DIR/populate/discogs_xml.py" "$part" "$@" \
        | ch --query "INSERT INTO \`$DB\`.\`$s\` FORMAT JSONEachRow" \
             --input_format_skip_unknown_fields 1 --input_format_defaults_for_omitted_fields 1 \
             --input_format_json_named_tuples_as_objects 0
    replace_from_staging "$target" "$s"
    rm -f "$file"
    log "$target: $(table_rows "$target") rows"
}

# discogs_load <dump date>: all five tables. Tracks come out of the same pass over releases.xml.
discogs_load() {
    local date="$1"
    cd "$WORK_DIR"
    if discogs_wanted artists; then discogs_load_part "$date" artists discogs_artists; fi
    if discogs_wanted labels;  then discogs_load_part "$date" labels  discogs_labels;  fi
    if discogs_wanted masters; then discogs_load_part "$date" masters discogs_masters; fi
    discogs_wanted releases || return 0

    local tracks="$WORK_DIR/tracks.jsonl"
    rm -f "$tracks"
    discogs_load_part "$date" releases discogs_releases --tracks "$tracks"

    local s; s="$(create_staging discogs_tracks)"
    log "loading tracks ($(du -h "$tracks" | cut -f1))"
    ch_insert_file "$s" "$tracks" JSONEachRow --input_format_skip_unknown_fields 1 \
        --input_format_json_named_tuples_as_objects 0
    replace_from_staging discogs_tracks "$s"
    rm -f "$tracks"
    log "discogs_tracks: $(table_rows discogs_tracks) rows"
}
