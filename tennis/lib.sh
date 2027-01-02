# Tennis My Life's match database: every professional match they have a record of, from Wimbledon
# 1877 to whatever finished this morning, as a few hundred small CSVs served over HTTPS.
#
# The whole thing is 118 MB, so there is no incremental loading and no state to keep: every run
# rebuilds the tables from the current files through a staging table, which is also how a correction
# upstream - and they make them - reaches us. The rankings are the exception; see below.
#
# All the match files share one 50-column schema, the one Jeff Sackmann's tennis_atp repository
# established, plus an `indoor` column. The amateur file puts the four rank columns at the end
# instead of the middle, which costs nothing: CSVWithNames matches by name.

TML_BASE="https://stats.tennismylife.org"
TML_API="$TML_BASE/api/data-files"

# tml_files -> the file listing, cached for the run
tml_files() {
    local f="$WORK_DIR/files.json"
    [ -s "$f" ] || curl -sSL --max-time 120 "$TML_API" -o "$f" || die "could not list the data files"
    echo "$f"
}

# tml_urls <python regex over the file name> -> one URL, or "{url1,url2,...}" for the url() table
# function. A brace list of one is not a brace list to ClickHouse - it reads "{https" as a protocol
# and gives up - so a single match is returned bare. Empty when nothing matches, which callers check.
tml_urls() {
    python3 - "$(tml_files)" "$1" <<'PY'
import json, re, sys
files = json.load(open(sys.argv[1]))["files"]
pat = re.compile(sys.argv[2])
urls = sorted(f["url"] for f in files if pat.fullmatch(f["name"]))
print(urls[0] if len(urls) == 1 else "{" + ",".join(urls) + "}" if urls else "")
PY
}

# Every match file is read as text and cast here rather than letting the CSV reader infer: the files
# are full of empty fields, a seed or a rank or a height that nobody recorded, and inference on a
# column that is empty for its first thousand rows is how a load goes quietly wrong.
TML_MATCH_STRUCTURE="
    tourney_id String, tourney_name String, surface String, draw_size String, tourney_level String,
    indoor String, tourney_date String, match_num String, winner_id String, winner_seed String,
    winner_entry String, winner_name String, winner_hand String, winner_ht String, winner_ioc String,
    winner_age String, winner_rank String, winner_rank_points String, loser_id String,
    loser_seed String, loser_entry String, loser_name String, loser_hand String, loser_ht String,
    loser_ioc String, loser_age String, loser_rank String, loser_rank_points String, score String,
    best_of String, round String, minutes String, w_ace String, w_df String, w_svpt String,
    w_1stIn String, w_1stWon String, w_2ndWon String, w_SvGms String, w_bpSaved String,
    w_bpFaced String, l_ace String, l_df String, l_svpt String, l_1stIn String, l_1stWon String,
    l_2ndWon String, l_SvGms String, l_bpSaved String, l_bpFaced String"

# tml_match_select <tour> <urls> <live 0|1>
tml_match_select() {
    cat <<SQL
SELECT
    '$1' AS tour,
    toUInt8($3) AS live,
    tourney_id,
    tourney_name,
    surface,
    toUInt16OrZero(draw_size) AS draw_size,
    tourney_level,
    indoor,
    -- YYYYMMDD as text. Date32, because the amateur file starts in 1877 and Date would clamp every
    -- match before 1970 to the same day.
    toDate32OrDefault(concat(substring(tourney_date, 1, 4), '-', substring(tourney_date, 5, 2), '-',
                             substring(tourney_date, 7, 2)), toDate32('1970-01-01')) AS tourney_date,
    toUInt32OrZero(match_num) AS match_num,
    winner_id,
    toUInt16OrZero(winner_seed) AS winner_seed,
    winner_entry, winner_name, winner_hand,
    toUInt16OrZero(winner_ht) AS winner_ht,
    winner_ioc,
    toFloat32OrZero(winner_age) AS winner_age,
    toUInt32OrZero(winner_rank) AS winner_rank,
    toUInt32OrZero(winner_rank_points) AS winner_rank_points,
    loser_id,
    toUInt16OrZero(loser_seed) AS loser_seed,
    loser_entry, loser_name, loser_hand,
    toUInt16OrZero(loser_ht) AS loser_ht,
    loser_ioc,
    toFloat32OrZero(loser_age) AS loser_age,
    toUInt32OrZero(loser_rank) AS loser_rank,
    toUInt32OrZero(loser_rank_points) AS loser_rank_points,
    score,
    toUInt8OrZero(best_of) AS best_of,
    round,
    toUInt16OrZero(minutes) AS minutes,
    toUInt16OrZero(w_ace), toUInt16OrZero(w_df), toUInt16OrZero(w_svpt), toUInt16OrZero(w_1stIn),
    toUInt16OrZero(w_1stWon), toUInt16OrZero(w_2ndWon), toUInt16OrZero(w_SvGms),
    toUInt16OrZero(w_bpSaved), toUInt16OrZero(w_bpFaced),
    toUInt16OrZero(l_ace), toUInt16OrZero(l_df), toUInt16OrZero(l_svpt), toUInt16OrZero(l_1stIn),
    toUInt16OrZero(l_1stWon), toUInt16OrZero(l_2ndWon), toUInt16OrZero(l_SvGms),
    toUInt16OrZero(l_bpSaved), toUInt16OrZero(l_bpFaced)
FROM url('$2', CSVWithNames, '$TML_MATCH_STRUCTURE')
SQL
}

# tml_load_matches <table>
# Five sets of files into one table: the ATP tour, the Challenger tour, the WTA tour, ATP qualifying
# draws, the amateur era - and the three "ongoing" files, which hold the matches of tournaments that
# are still being played. Those are not in the yearly files yet, so they are not duplicates; they
# move into the yearly file when the tournament ends, and because every run rebuilds the table from
# scratch they never linger here as one.
tml_load_matches() {
    local t="$1" s urls
    s="$(create_staging "$t")"
    local spec
    for spec in \
        "atp:[0-9]{4}\.csv:0" \
        "atp:ongoing_tourneys\.csv:1" \
        "challenger:[0-9]{4}_challenger\.csv:0" \
        "challenger:challenger_ongoing_tourneys\.csv:1" \
        "wta:[0-9]{4}_wta\.csv:0" \
        "wta:wta_ongoing_tourneys\.csv:1" \
        "atp_quali:atp_quali/[0-9]{4}_atp_quali\.csv:0" \
        "amateur:atp_matches_amateur\.csv:0"; do
        local tour="${spec%%:*}" rest="${spec#*:}"
        local pattern="${rest%:*}" live="${rest##*:}"
        urls="$(tml_urls "$pattern")"
        if [ -z "$urls" ]; then
            # A finished season does not stop existing because its file did. The amateur era
            # (1877 on) left the listing in December 2026; what the table holds is carried over.
            [ "$live" = 0 ] || { log "no files match $pattern"; continue; }
            warn "no files match $pattern; keeping the matches already loaded"
            ch_query "INSERT INTO \`$DB\`.\`$s\` SELECT * FROM \`$DB\`.\`$t\` WHERE tour = '$tour' AND live = 0"
            continue
        fi
        # Thirteen rows of the amateur file carry an extra empty field for each player, which shifts
        # everything after the name. They are skipped rather than read crooked.
        ch_query "INSERT INTO \`$DB\`.\`$s\` $(tml_match_select "$tour" "$urls" "$live")" \
            --input_format_allow_errors_num 50 --max_download_threads 4
        log "$tour$([ "$live" = 1 ] && printf ' (in progress)'): $(ch_query "SELECT count() FROM \`$DB\`.\`$s\` WHERE tour = '$tour' AND live = $live") matches"
    done
    replace_from_staging "$t" "$s"
}

# tml_load_players <table>
tml_load_players() {
    local t="$1" urls
    urls="$(tml_urls 'ATP_Database\.csv')"
    [ -n "$urls" ] || die "the player database is not in the file listing"
    full_load "$t" "
        SELECT
            id AS player_id,
            player AS name,
            atpname AS atp_name,
            toDate32OrDefault(concat(substring(birthdate, 1, 4), '-', substring(birthdate, 5, 2), '-',
                                     substring(birthdate, 7, 2)), toDate32('1970-01-01')) AS birthdate,
            toUInt16OrZero(weight) AS weight,
            toUInt16OrZero(height) AS height,
            toUInt16OrZero(turnedpro) AS turned_pro,
            birthplace, coaches, hand, backhand, ioc
        FROM url('$urls', CSVWithNames,
            'id String, player String, atpname String, birthdate String, weight String,
             height String, turnedpro String, birthplace String, coaches String, hand String,
             backhand String, ioc String')" --input_format_allow_errors_num 50
}

# tml_load_rankings <table>
# Appended, not rebuilt: the source publishes one dated ranking file and replaces it, so a rebuild
# would throw away every snapshot but the newest. Only files this table has not seen are read.
tml_load_rankings() {
    local t="$1" f d urls=()
    while IFS= read -r f; do
        d="$(sed -E 's/^atp_rankings_(.*)\.csv$/\1/' <<<"$f")"
        [ "$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE snapshot_date = '$d'")" = 0 ] || continue
        ch_query "INSERT INTO \`$DB\`.\`$t\`
            SELECT toDate('$d') AS snapshot_date, playerId AS player_id,
                   toUInt32OrZero(rank) AS rank, toUInt32OrZero(points) AS points
            FROM url('$TML_BASE/data/$f', CSVWithNames, 'playerId String, rank String, points String')"
        log "rankings $d: $(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE snapshot_date = '$d'") players"
    done < <(python3 -c "
import json, re, sys
for x in sorted(f['name'] for f in json.load(open('$(tml_files)'))['files']):
    if re.fullmatch(r'atp_rankings_\d{4}-\d{2}-\d{2}\.csv', x): print(x)
")
}
