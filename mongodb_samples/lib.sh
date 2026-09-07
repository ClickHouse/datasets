# MongoDB's Atlas sample databases. The official distribution is a mongorestore archive, which needs
# mongorestore to open; this uses a mirror of the same collections as JSON, one document per line.
MONGO_REPO="neelabalan/mongodb-sample-dataset"
MONGO_API="https://api.github.com/repos/$MONGO_REPO/contents"
MONGO_RAW="https://raw.githubusercontent.com/$MONGO_REPO/main"

# mongo_collections -> "database collection" per line
mongo_collections() {
    local out="$WORK_DIR/collections.txt" db
    if [ ! -s "$out" ]; then
        for db in $(curl -fsS --max-time 120 --retry 5 "$MONGO_API/" | jq -r '.[] | select(.type=="dir") | .name'); do
            curl -fsS --max-time 120 --retry 5 "$MONGO_API/$db" \
                | jq -r --arg db "$db" '.[] | select(.name | endswith(".json")) | "\($db) \(.name | rtrimstr(".json"))"'
        done > "$out.tmp"
        [ -s "$out.tmp" ] || die "no sample collections found"
        mv "$out.tmp" "$out"
    fi
    cat "$out"
}

# mongo_load <staging table>
mongo_load() {
    local t="$1" db coll
    while read -r db coll; do
        [ -n "$coll" ] || continue
        ch_query "INSERT INTO \`$DB\`.\`$t\`
            SELECT '$db', '$coll', json
            FROM url('$MONGO_RAW/$db/$coll.json', JSONAsObject, 'json JSON')
            SETTINGS max_http_get_redirects = 5" \
            || warn "$db/$coll could not be read"
    done < <(mongo_collections)
}
