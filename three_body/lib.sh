# three_body: parse six orbit catalogues, integrate every orbit over one period, load both.

TB_REPO="${TB_REPO:-https://github.com/sjtu-liao/three-body.git}"
TB_JOBS="${TB_JOBS:-16}"          # parallel integrator shards
TB_RTOL="${TB_RTOL:-1e-12}"       # relative tolerance of the step controller

tb_checkout() {
    local d="$WORK_DIR/three-body"
    if [ -d "$d/.git" ]; then (cd "$d" && git fetch -q --depth 1 origin && git reset -q --hard origin/HEAD)
    else git clone -q --depth 1 "$TB_REPO" "$d"; fi
    (cd "$d" && git rev-parse HEAD)
}

tb_build() {
    gcc -O3 -o "$WORK_DIR/integrate" "$DATASET_DIR/integrate.c" -lm
}

# tb_catalogue -> $WORK_DIR/orbits.tsv
tb_catalogue() {
    python3 "$DATASET_DIR/catalogue.py" "$WORK_DIR/three-body" > "$WORK_DIR/orbits.tsv.tmp"
    mv "$WORK_DIR/orbits.tsv.tmp" "$WORK_DIR/orbits.tsv"
    log "catalogue: $(wc -l < "$WORK_DIR/orbits.tsv") orbits"
}

# tb_trajectories
# Integrates every orbit and streams the result straight into the staging table as RowBinary.
# Sixteen shards, each its own integrator process and its own client, all inserting into the
# same staging table - concurrent inserts make their own parts and do not contend.
tb_trajectories() {
    local s; s="$(create_staging three_body_trajectories)"
    local i pids=()
    rm -f "$WORK_DIR"/summary-*.tsv
    for ((i = 0; i < TB_JOBS; i++)); do
        (
            awk -F'\t' -v k="$i" -v n="$TB_JOBS" \
                'NR % n == k { printf "%s", $1; for (j = 7; j <= 28; j++) printf " %s", $j; print "" }' \
                "$WORK_DIR/orbits.tsv" \
            | "$WORK_DIR/integrate" "$WORK_DIR/summary-$i.tsv" "$TB_RTOL" \
            | ch --min_insert_block_size_rows 8000000 --max_insert_threads 2 \
                 --query "INSERT INTO \`$DB\`.\`$s\` FORMAT RowBinary"
        ) &
        pids+=($!)
    done
    local p rc=0
    for p in "${pids[@]}"; do wait "$p" || rc=1; done
    [ "$rc" = 0 ] || die "an integrator shard failed"
    cat "$WORK_DIR"/summary-*.tsv > "$WORK_DIR/summary.tsv"
    log "integrated $(wc -l < "$WORK_DIR/summary.tsv") orbits"
    replace_from_staging three_body_trajectories "$s" move
}

# tb_orbits - the catalogue, with the integration summary spliced in
#
# An awk join rather than a SQL one: both sides are 148,137 rows keyed on a dense integer, the
# summary fits in a hash in a few megabytes, and the staging table already has the columns in
# this order so the result goes in as plain TSV with no structure to declare. The three
# integration columns go in front of source_file, which is the last column of the schema.
tb_orbits() {
    awk -F'\t' -v OFS='\t' '
        NR == FNR { d[$1] = $2 OFS $3 OFS $4 OFS $5; next }
        {
            source = $NF; $NF = ""
            sub(/\t$/, "")
            print $0, (($1 in d) ? d[$1] : "0" OFS "0" OFS "0" OFS "0"), source
        }' "$WORK_DIR/summary.tsv" "$WORK_DIR/orbits.tsv" > "$WORK_DIR/orbits-full.tsv"
    local s; s="$(create_staging three_body_orbits)"
    ch_insert_file "$s" "$WORK_DIR/orbits-full.tsv" TSV
    replace_from_staging three_body_orbits "$s"
}

# tb_pictures - the 4,720 published plots, as blobs
tb_pictures() {
    local s; s="$(create_staging three_body_pictures)"
    python3 "$DATASET_DIR/pictures.py" "$WORK_DIR/three-body" "$WORK_DIR/orbits.tsv" \
        | ch --query "INSERT INTO \`$DB\`.\`$s\` FORMAT RowBinary"
    replace_from_staging three_body_pictures "$s"
}
