# SVHN cropped digits (format 2), from the dataset's page at Stanford.
#
# http://ufldl.stanford.edu/housenumbers/  -  Netzer, Wang, Coates, Bissacco, Wu and Ng, "Reading
# Digits in Natural Images with Unsupervised Feature Learning", NIPS Workshop on Deep Learning
# and Unsupervised Feature Learning, 2011. Non-commercial use only.
#
# Three MATLAB files, one per split. convert.py reads each with scipy and writes RowBinary with the
# pixels transposed into the planar layout cifar10 uses. All three go into one staging table, are
# counted per split against what the source states, and only then is the table swapped - so a run
# is repeatable and never leaves a table with one split missing.
#
# Format 1 - the full photographs with a bounding box per digit, in an HDF5 digitStruct.mat - is
# not loaded: its images are PNGs, and the boxes are what this table already is, cut out.
SVHN_BASE="${SVHN_BASE:-http://ufldl.stanford.edu/housenumbers}"

# split, the number of images the dataset page states, and the checksum torchvision pins.
SVHN_SPLITS="train:73257:e26dedcc434d2e4c54c9b2d4a06d8373
test:26032:eb5a983be6a315427106f1b164d9cef3
extra:531131:a93ce644f1a588dc4d68dda5feec44a7"

md5_ok() { [ -s "$1" ] && [ "$(md5sum < "$1" | cut -d' ' -f1)" = "$2" ]; }

svhn_prereqs() {
    ensure_prereqs clickhouse curl python3
    # -E -P, not -I: scipy and numpy live in the user site, which -I hides. -P still keeps the
    # script's own directory off sys.path and -E ignores PYTHONPATH and friends.
    python3 -E -P -c 'import scipy.io, numpy' 2>/dev/null || pip_install numpy scipy
    python3 -E -P -c 'import scipy.io, numpy' || die "scipy could not be installed"
}

# svhn_download <split> <md5>   into $WORK_DIR/download/, resuming, until the checksum matches
svhn_download() {
    local f="$1_32x32.mat" md5="$2" dir="$WORK_DIR/download" try rc
    mkdir -p "$dir"
    for try in 1 2 3 4 5; do
        md5_ok "$dir/$f" "$md5" && return 0
        log "downloading $f (attempt $try)"
        rc=0
        curl -fsSL --retry 5 --retry-delay 10 --speed-limit 1024 --speed-time 120 \
             -C - -o "$dir/$f" "$SVHN_BASE/$f" || rc=$?
        if [ "$rc" = 0 ] && ! md5_ok "$dir/$f" "$md5"; then
            warn "$f: downloaded in full but the checksum is wrong; starting again"
            rm -f "$dir/$f"
        fi
    done
    die "$f: could not download a file with the expected checksum"
}

svhn_load() {
    local split n md5 s qid rows got
    local line
    for line in $SVHN_SPLITS; do
        IFS=: read -r split n md5 <<<"$line"
        svhn_download "$split" "$md5"
    done

    s="$(create_staging svhn)"
    for line in $SVHN_SPLITS; do
        IFS=: read -r split n md5 <<<"$line"
        qid="svhn-$split-$(date -u +%s%N)"
        # Piped, not staged in a file: extra is 1.6 GB of pixels. A conversion that dies half way
        # leaves rows in the staging table, and the count below refuses to swap it in.
        python3 -E -P "$DATASET_DIR/convert.py" "$split" "$WORK_DIR/download/${split}_32x32.mat" \
            | ch --query_id "$qid" --query "INSERT INTO \`$DB\`.\`$s\` (split, id, label, pixels) FORMAT RowBinary" \
            || die "$split: the conversion or the insert failed"
        rows="$(inserted_rows "$qid")"
        [ "$rows" = "$n" ] || die "$split: the insert wrote $rows rows, the source has $n"
        got="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\` WHERE split = '$split'")"
        [ "$got" = "$n" ] || die "$split: staging holds $got rows, the source has $n"
        log "$split: $(printf "%'d" "$n") digits"
    done
    replace_from_staging svhn "$s"
    log "svhn: $(printf "%'d" "$(table_rows svhn)") digits"
}
