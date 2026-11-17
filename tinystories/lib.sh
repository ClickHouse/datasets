HF="https://huggingface.co/datasets/roneneldan/TinyStories/resolve/main"

# ts_fetch <remote name> <local name>
# Mirrored to raw/ as well as fetched. Hugging Face is durable enough day to day, but this is one
# third-party repository with one owner, and the corpus is the artifact of a paper: if it goes,
# the stories are not regenerable - they were written by models that no longer answer the same way.
ts_fetch() {
    local remote="$1" local_name="$2"
    fetch "$HF/$remote" "$local_name" || die "could not download $remote"
    r2_upload "$local_name" "$(r2_raw_prefix "$local_name")"
}

# The V1 corpus with its instructions, out of the JSON archive.
ts_load_all() {
    local f="TinyStories_all_data.tar.gz" s
    ts_fetch "$f" "$f"
    s="$(create_staging tinystories)"
    log "parsing $f"
    # The parser's count goes to stderr and the rows to stdout, so the pipe carries only rows.
    # pipefail is on from common.sh: a parser that dies takes the insert down with it rather than
    # loading half a corpus and calling it done.
    python3 -I "$DATASET_DIR/parse.py" all "$f" 2>"$WORK_DIR/all.count" \
        | ch --query "INSERT INTO \`$DB\`.\`$s\` FORMAT JSONEachRow" \
        || die "the tinystories insert failed"
    replace_from_staging tinystories "$s"
    rm -f "$f"
    log "tinystories: $(printf "%'d" "$(table_rows tinystories)") stories ($(cat "$WORK_DIR/all.count"))"
}

# The V2 corpus, two plain files of stories separated by <|endoftext|>.
ts_load_v2() {
    local s split suffix f
    s="$(create_staging tinystories_v2)"
    for split in train validation; do
        # The split is "validation" and the file is "-valid.txt". Using the split name for both
        # 404s, which is how this was found.
        case "$split" in validation) suffix=valid ;; *) suffix="$split" ;; esac
        f="TinyStoriesV2-GPT4-${suffix}.txt"
        ts_fetch "$f" "$f"
        log "parsing $f"
        python3 -I "$DATASET_DIR/parse.py" v2 "$split" "$f" 2>"$WORK_DIR/$split.count" \
            | ch --query "INSERT INTO \`$DB\`.\`$s\` FORMAT JSONEachRow" \
            || die "the tinystories_v2 $split insert failed"
        log "$split: $(cat "$WORK_DIR/$split.count")"
        rm -f "$f"
    done
    replace_from_staging tinystories_v2 "$s"
    log "tinystories_v2: $(printf "%'d" "$(table_rows tinystories_v2)") stories"
}
