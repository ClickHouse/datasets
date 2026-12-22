# Market data of crypto exchanges authorised under MiCA, and the register of those exchanges.
# See README.md.

CASPS_URL="https://www.esma.europa.eu/sites/default/files/2024-12/CASPS.csv"

mica_markets() {
    python3 -I "$DATASET_DIR/collect.py" markets "$WORK_DIR/markets.tsv" || return 1
    ch --query "INSERT INTO \`$DB\`.mica_markets SELECT 'bitstamp', *, now()
        FROM input('market String, name String, base_currency String, counter_currency String, market_type String,
                    trading String, description String') FORMAT TSV" < "$WORK_DIR/markets.tsv"
}

# The table is a ReplacingMergeTree and trade ids only grow, so a repeated run adds nothing.
mica_trades() {
    local rc=0
    ch_query "SELECT market, max(trade_id) FROM \`$DB\`.mica_trades WHERE venue = 'bitstamp' GROUP BY market FORMAT TSV" \
        > "$WORK_DIR/last.tsv" || return 1
    python3 -I "$DATASET_DIR/collect.py" trades "$WORK_DIR/last.tsv" "$WORK_DIR/trades.tsv" || rc=1
    if [ -s "$WORK_DIR/trades.tsv" ]; then
        ch --query "INSERT INTO \`$DB\`.mica_trades SELECT 'bitstamp', * FROM input('market String, time DateTime(\'UTC\'),
            trade_id UInt64, price Decimal(38, 18), amount Decimal(38, 18), side String') FORMAT TSV" \
            < "$WORK_DIR/trades.tsv" || return 1
    fi
    log "$(wc -l < "$WORK_DIR/trades.tsv") new trades"
    return $rc
}

# mica_candles - one round: every market advances by up to MICA_PAGES requests. The number of markets
# that are not up to date yet goes to $WORK_DIR/more. A market's position is recorded after its rows
# are in the table; dying in between repeats a round, which the ReplacingMergeTree absorbs.
mica_candles() {
    local out="$WORK_DIR/candles" state="$STATE_DIR/candles" rc=0 f
    rm -rf "$out"; mkdir -p "$out" "$state"
    python3 -I "$DATASET_DIR/collect.py" candles "$state" "$out" > "$WORK_DIR/more" || rc=1
    # A market that failed half way has rows and no position: they are written again next time.
    if [ -n "$(find "$out" -name '*.tsv' -size +0 -print -quit)" ]; then
        find "$out" -name '*.tsv' -exec cat {} + | ch --max_insert_block_size 20000000 --min_insert_block_size_rows 20000000 \
            --min_insert_block_size_bytes 4000000000 --query "INSERT INTO \`$DB\`.mica_candles SELECT 'bitstamp', * FROM input('market String,
            time DateTime(\'UTC\'), open Decimal(38, 18), high Decimal(38, 18), low Decimal(38, 18), close Decimal(38, 18),
            volume Decimal(38, 18)') FORMAT TSV" || return 1
    fi
    log "$(find "$out" -name '*.tsv' -exec cat {} + | wc -l) minutes, $(cat "$WORK_DIR/more") markets with more to load"
    for f in "$out"/*.state; do [ ! -e "$f" ] || mv "$f" "$state/$(basename "$f" .state)"; done
    return $rc
}

# The register is edited by hand: some services lack their letter, separators vary, and one row has its
# columns shifted. The services are recognised by their wording, and a date that is not one is NULL.
mica_casps() {
    FETCH_FORCE=1 fetch "$CASPS_URL" "$WORK_DIR/casps.csv" || return 1
    local rows; rows="$(ch_local --query "SELECT count() FROM file('$WORK_DIR/casps.csv', CSVWithNames)")"
    [ "$rows" -ge 100 ] || { warn "the register has only $rows rows"; return 1; }
    ch_insert_local mica_casps "
        WITH ['custody', 'operation of a trading platform', 'crypto-assets for funds', 'for other crypto', 'execution of orders',
              'placing of', 'reception and transmission', 'providing advice', 'portfolio management', 'transfer services'] AS wording,
             ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j'] AS letters,
             s -> toDate(parseDateTimeOrNull(trim(s), '%d/%m/%Y', 'UTC')) AS day
        SELECT today() AS snapshot_date, trim(ae_lei) AS lei, trim(ae_lei_name) AS name, trim(ae_commercial_name) AS commercial_name,
            trim(ae_homeMemberState) AS home_country, trim(ae_competentAuthority) AS authority, trim(ae_address) AS address,
            trim(ae_website) AS website, trim(ae_website_platform) AS platform_website,
            day(ac_authorisationNotificationDate) AS authorised, day(ac_authorisationEndDate) AS authorisation_ended,
            arrayFilter((l, w) -> position(lower(ac_serviceCode), w) > 0, letters, wording) AS services,
            arraySort(arrayDistinct(extractAll(ac_serviceCode_cou, '\\\\b[A-Z]{2}\\\\b'))) AS countries,
            trim(ac_comments) AS comments, trim(ac_legal_basis) AS legal_basis, day(ac_lastupdate) AS last_update
        FROM file('$WORK_DIR/casps.csv', CSVWithNames, 'ae_competentAuthority String, ae_homeMemberState String, ae_lei_name String,
            ae_lei String, ae_commercial_name String, ae_address String, ae_website String, ae_website_platform String,
            ac_authorisationNotificationDate String, ac_authorisationEndDate String, ac_serviceCode String,
            ac_serviceCode_cou String, ac_comments String, ac_lastupdate String, ac_legal_basis String')"
}
