# MovieLens, every release GroupLens publishes, from https://files.grouplens.org/datasets/movielens/
#
# Eight archives, frozen: GroupLens has not changed ml-100k to ml-25m since 2019, ml-latest since
# July 2023 or ml-32m since October 2023. So the load is a full rebuild of every table through a
# staging table - a few minutes - and a re-run replaces rather than appends.
#
# The server's certificate chain is incomplete: files.grouplens.org sends its leaf and two
# intermediates ending at "emSign Root TLS CA - G1", cross-signed by "emSign Root CA - G1", and
# that root is in Mozilla's bundle but not in this machine's ca-certificates. curl fails with
# "unable to get local issuer certificate". The fix is the root, not -k: Mozilla's bundle as
# curl.se publishes it - fetched over a connection the system store does verify - is passed as
# --cacert for GroupLens alone, and the chain checks against it.
#
# Every zip is checked against the MD5 GroupLens publishes beside it. Those .md5 files come in
# two formats - 'MD5 (ml-1m.zip) = c4d9...' and 'c4d9...  ml-25m.zip' - so the digest is taken
# as the one run of 32 hex digits in the file.
ML_BASE="${ML_BASE:-https://files.grouplens.org/datasets/movielens}"
ML_RELEASES="${ML_RELEASES:-ml-100k ml-1m ml-10m ml-20m ml-25m ml-32m ml-latest ml-latest-small}"
ML_CA="$STATE_DIR/cacert.pem"
ML_SRC="$WORK_DIR/x"

ml_curl() { curl -fsSL --retry 5 --retry-delay 10 --max-time 3600 --cacert "$ML_CA" "$@"; }

ml_fetch_ca() {
    curl -fsSL --retry 5 -m 300 https://curl.se/ca/cacert.pem -o "$ML_CA.tmp" \
        || die "could not fetch Mozilla's CA bundle from curl.se"
    grep -q 'emSign Root CA - G1' "$ML_CA.tmp" || die "Mozilla's CA bundle no longer has emSign Root CA - G1"
    mv "$ML_CA.tmp" "$ML_CA"
}

# ml_fetch <release>: the verified zip, unpacked into $ML_SRC/<release>/
ml_fetch() {
    local r="$1" zip="$WORK_DIR/$1.zip" want have top
    want="$(ml_curl "$ML_BASE/$r.zip.md5" | grep -oE '\b[0-9a-f]{32}\b' | head -1)" \
        || die "$r: no published MD5"
    [ -n "$want" ] || die "$r: the .md5 file holds no digest"
    have="$( [ -s "$zip" ] && md5sum "$zip" | cut -d' ' -f1 || true)"
    if [ "$have" != "$want" ]; then
        log "$r: downloading"
        ml_curl -o "$zip.tmp" "$ML_BASE/$r.zip" || die "$r: download failed"
        have="$(md5sum "$zip.tmp" | cut -d' ' -f1)"
        [ "$have" = "$want" ] || die "$r: MD5 $have, GroupLens publishes $want"
        mv "$zip.tmp" "$zip"
    fi
    # A release zip holds one top-level directory, not always named after the release: ml-10m.zip
    # unpacks to ml-10M100K/. ml-20m-youtube.zip holds a bare file instead. Unpack into an empty
    # directory and take whatever it made.
    rm -rf "$ML_SRC/$r.tmp" "$ML_SRC/$r"
    mkdir -p "$ML_SRC/$r.tmp"
    unzip -q "$zip" -d "$ML_SRC/$r.tmp"
    top="$(find "$ML_SRC/$r.tmp" -mindepth 1 -maxdepth 1)"
    if [ "$(wc -l <<<"$top")" = 1 ] && [ -d "$top" ]; then
        mv "$top" "$ML_SRC/$r"
        rm -rf "$ML_SRC/$r.tmp"
    else
        [ -z "$(find "$ML_SRC/$r.tmp" -mindepth 1 -maxdepth 1 -type d)" ] || die "$r: unexpected layout"
        mv "$ML_SRC/$r.tmp" "$ML_SRC/$r"
    fi
}

# The trailers: ml-20m-youtube, one CSV, keyed to ml-20m's movie ids.
ml_load_trailers() {
    local t=movielens_trailers s f="$ML_SRC/ml-20m-youtube/ml-youtube.csv" want got
    ml_csv "$f" youtubeId,movieId,title
    s="$(create_staging "$t")"
    ch_insert_local "$s" "SELECT movie_id, trimRight(youtube_id, '/') AS youtube_id, title
        FROM file('$f', CSV, 'youtube_id String, movie_id UInt32, title String')" --input_format_csv_skip_first_lines 1
    want="$(awk 'END { print NR - 1 }' "$f")"
    got="$(table_rows "$s")"
    [ "$got" = "$want" ] || die "$t: $got rows, the source file has $want"
    log "$t: $(printf "%'d" "$got") rows"
    replace_from_staging "$t" "$s"
}

# Which entity each release has, and where.
ml_has() { # ml_has <release> <entity>
    local d="$ML_SRC/$1"
    case "$2" in
        movies)  return 0 ;;
        users)   [ "$1" = ml-100k ] || [ "$1" = ml-1m ] ;;
        ratings) return 0 ;;
        tags)    [ -f "$d/tags.dat" ] || [ -f "$d/tags.csv" ] ;;
        links)   [ -f "$d/links.csv" ] ;;
        genome_scores) [ -f "$d/genome-scores.csv" ] ;;
        genome_tags)   [ -f "$d/genome-tags.csv" ] ;;
    esac
}

# ml_source_rows <release> <entity>: how many records the source file has - its line count,
# less the header for a CSV. Lines are records in every one of these files: no quoted field
# spans a line (checked against Python's csv reader, file by file, 2026-12-03).
ml_source_rows() {
    local d="$ML_SRC/$1" f
    case "$1:$2" in
        ml-100k:movies)  f="$d/u.item" ;;
        ml-100k:users)   f="$d/u.user" ;;
        ml-100k:ratings) f="$d/u.data" ;;
        ml-1m:users)     f="$d/users.dat" ;;
        *:movies)        f="$d/movies.dat"; [ -f "$f" ] || f="$d/movies.csv" ;;
        *:ratings)       f="$d/ratings.dat"; [ -f "$f" ] || f="$d/ratings.csv" ;;
        *:tags)          f="$d/tags.dat"; [ -f "$f" ] || f="$d/tags.csv" ;;
        *:links)         f="$d/links.csv" ;;
        *:genome_scores) f="$d/genome-scores.csv" ;;
        *:genome_tags)   f="$d/genome-tags.csv" ;;
    esac
    awk -v csv="$([ "${f##*.}" = csv ] && echo 1 || echo 0)" 'END { print NR - csv }' "$f"
}

# The CSV files' headers, exactly. They are read positionally, so a header that is not this
# means the columns may not be either - stop rather than guess.
ml_csv() { # ml_csv <file> <expected header>
    [ "$(head -1 "$1" | tr -d '\r')" = "$2" ] || die "$1: header is '$(head -1 "$1" | tr -d '\r')', expected '$2'"
}

# ml_load_into <staging> <release> <entity>
ml_load_into() {
    local s="$1" r="$2" e="$3" d="$ML_SRC/$2" f
    local -a csv_settings=(--input_format_csv_skip_first_lines 1)
    case "$e:$r" in
        movies:*)
            python3 -I "$DATASET_DIR/convert.py" movies "$r" "$d" | ch --query "INSERT INTO \`$DB\`.\`$s\`
                (release, movie_id, title, name, year, genres, release_date, imdb_url)
                SELECT '$r', * FROM input('movie_id UInt32, title String, name String, year Nullable(UInt16),
                    genres Array(String), release_date Nullable(Date), imdb_url String') FORMAT TabSeparated" ;;
        users:*)
            python3 -I "$DATASET_DIR/convert.py" users "$r" "$d" | ch --query "INSERT INTO \`$DB\`.\`$s\`
                (release, user_id, gender, age, age_range, occupation, occupation_code, zip_code)
                SELECT '$r', * FROM input('user_id UInt32, gender String, age UInt8, age_range String,
                    occupation String, occupation_code Nullable(UInt8), zip_code String') FORMAT TabSeparated" ;;
        ratings:ml-100k|ratings:ml-1m|ratings:ml-10m)
            python3 -I "$DATASET_DIR/convert.py" ratings "$r" "$d" | ch --query "INSERT INTO \`$DB\`.\`$s\`
                (release, user_id, movie_id, rating, timestamp, splits)
                SELECT '$r', user_id, movie_id, rating, toDateTime(ts, 'UTC'), splits
                FROM input('user_id UInt32, movie_id UInt32, rating Float32, ts UInt32, splits Array(String)')
                FORMAT TabSeparated" ;;
        tags:ml-10m)
            python3 -I "$DATASET_DIR/convert.py" tags "$r" "$d" | ch --query "INSERT INTO \`$DB\`.\`$s\`
                (release, user_id, movie_id, tag, timestamp)
                SELECT '$r', user_id, movie_id, tag, toDateTime(ts, 'UTC')
                FROM input('user_id UInt32, movie_id UInt32, tag String, ts UInt32') FORMAT TabSeparated" ;;
        ratings:*)
            f="$d/ratings.csv"; ml_csv "$f" userId,movieId,rating,timestamp
            ch_insert_local "$s" "SELECT '$r' AS release, user_id, movie_id, rating, toDateTime(ts, 'UTC') AS timestamp
                FROM file('$f', CSV, 'user_id UInt32, movie_id UInt32, rating Float32, ts UInt32')" "${csv_settings[@]}" ;;
        tags:*)
            f="$d/tags.csv"; ml_csv "$f" userId,movieId,tag,timestamp
            ch_insert_local "$s" "SELECT '$r' AS release, user_id, movie_id, tag, toDateTime(ts, 'UTC') AS timestamp
                FROM file('$f', CSV, 'user_id UInt32, movie_id UInt32, tag String, ts UInt32')" "${csv_settings[@]}" ;;
        links:*)
            f="$d/links.csv"; ml_csv "$f" movieId,imdbId,tmdbId
            ch_insert_local "$s" "SELECT '$r' AS release, movie_id, imdb_id, tmdb_id
                FROM file('$f', CSV, 'movie_id UInt32, imdb_id UInt32, tmdb_id Nullable(UInt32)')" "${csv_settings[@]}" ;;
        genome_scores:*)
            f="$d/genome-scores.csv"; ml_csv "$f" movieId,tagId,relevance
            ch_insert_local "$s" "SELECT '$r' AS release, movie_id, tag_id, relevance
                FROM file('$f', CSV, 'movie_id UInt32, tag_id UInt16, relevance Float32')" "${csv_settings[@]}" ;;
        genome_tags:*)
            f="$d/genome-tags.csv"; ml_csv "$f" tagId,tag
            ch_insert_local "$s" "SELECT '$r' AS release, tag_id, tag
                FROM file('$f', CSV, 'tag_id UInt16, tag String')" "${csv_settings[@]}" ;;
        *) die "no loader for $e of $r" ;;
    esac
}

# ml_load <entity>: every release's rows of one table, staged, counted against the source files,
# swapped in.
ml_load() {
    local e="$1" t="movielens_$1" s r want got bad=0
    s="$(create_staging "$t")"
    for r in $ML_RELEASES; do
        ml_has "$r" "$e" || continue
        ml_load_into "$s" "$r" "$e" || die "$t: loading $r failed"
        want="$(ml_source_rows "$r" "$e")"
        got="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\` WHERE release = '$r'")"
        if [ "$got" != "$want" ]; then
            warn "$t: $r has $got rows, the source file has $want"
            bad=1
        else
            log "$t: $r $(printf "%'d" "$got") rows"
        fi
    done
    [ "$bad" = 0 ] || die "$t: row counts do not match the source; the table is left as it was"
    replace_from_staging "$t" "$s"
}
