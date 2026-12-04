# CIFAR-10 and CIFAR-100, from the binary tarballs at the University of Toronto.
#
# https://www.cs.toronto.edu/~kriz/cifar.html  -  Krizhevsky, "Learning Multiple Layers of
# Features from Tiny Images", 2009. No licence is stated.
#
# The "binary version" of each tarball is chosen over the Python pickles and the MATLAB files
# because its records are already what the table stores: a label byte or two and then the 3,072
# pixel bytes, uncompressed. convert.py adds the split, the index and the label names and passes
# the pixels through untouched.
#
# Each table is one unit, loaded whole into a staging table and swapped in, so a run is
# repeatable: a second run produces the same table rather than a doubled one.
CIFAR_BASE="${CIFAR_BASE:-https://www.cs.toronto.edu/~kriz}"

# The checksums torchvision pins for these files, so a truncated or replaced download is caught
# before anything is converted. The server is slow - measured at 150-250 KB/s on 2026-12-03, about
# fifteen minutes a file - and drops connections, so the download resumes rather than restarts.
declare -A CIFAR_MD5=(
    [cifar-10-binary.tar.gz]=c32a1d4ab5d03f1284b67883e8d87530
    [cifar-100-binary.tar.gz]=03b5dce01913d631647c71ecec9e9cb8
)

# md5_ok <file> <md5>
md5_ok() { [ -s "$1" ] && [ "$(md5sum < "$1" | cut -d' ' -f1)" = "$2" ]; }

# cifar_download <file>   into $WORK_DIR/download/, resuming, until the checksum matches
cifar_download() {
    local f="$1" dir="$WORK_DIR/download" try rc
    mkdir -p "$dir"
    for try in 1 2 3 4 5 6 7 8 9 10; do
        md5_ok "$dir/$f" "${CIFAR_MD5[$f]}" && return 0
        log "downloading $f (attempt $try)"
        rc=0
        curl -fsSL --retry 5 --retry-delay 10 --speed-limit 1024 --speed-time 120 \
             -C - -o "$dir/$f" "$CIFAR_BASE/$f" || rc=$?
        # curl finished and the file is still wrong: resuming it would go on being wrong forever.
        if [ "$rc" = 0 ] && ! md5_ok "$dir/$f" "${CIFAR_MD5[$f]}"; then
            warn "$f: downloaded in full but the checksum is wrong; starting again"
            rm -f "$dir/$f"
        fi
    done
    die "$f: could not download a file with the expected checksum"
}

# cifar_load <10|100>
cifar_load() {
    local kind="$1" t="cifar$1" f="cifar-$1-binary.tar.gz" rb s qid rows expected=60000 cols
    case "$kind" in
        10)  cols="split, batch, batch_index, id, label, label_name, pixels" ;;
        100) cols="split, id, coarse_label, coarse_label_name, label, label_name, pixels" ;;
        *)   die "cifar_load: unknown kind $kind" ;;
    esac
    cifar_download "$f"
    rb="$WORK_DIR/$t.rowbinary"
    python3 -I "$DATASET_DIR/convert.py" "$kind" "$WORK_DIR/download/$f" > "$rb.tmp" \
        || die "$t: could not convert $f"
    mv "$rb.tmp" "$rb"

    s="$(create_staging "$t")"
    qid="cifar-$t-$(date -u +%s%N)"
    ch --query_id "$qid" --query "INSERT INTO \`$DB\`.\`$s\` ($cols) FORMAT RowBinary" < "$rb" \
        || die "$t: the insert failed"
    rows="$(inserted_rows "$qid")"
    # Counted twice and independently: what the insert says it wrote, and what the staging table
    # holds. 60,000 is the size both reports and every loader agree on.
    [ "$rows" = "$expected" ] || die "$t: the insert wrote $rows rows, expected $expected"
    [ "$(table_rows "$s")" = "$expected" ] || die "$t: staging holds $(table_rows "$s") rows, expected $expected"
    replace_from_staging "$t" "$s"
    rm -f "$rb"
    log "$t: $(printf "%'d" "$(table_rows "$t")") images"
}
