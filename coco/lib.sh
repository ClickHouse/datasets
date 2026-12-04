# COCO 2017, from images.cocodataset.org.
#
# Nine zips, 49.5 GB: the four image splits and five annotation archives. Everything is read
# where it lies - the JPEGs and the panoptic PNGs straight out of their zips by clickhouse-local
# (`file('x.zip :: dir/*.jpg', RawBLOB)`), the JSON straight out of its zip by flatten.py - so
# nothing is unpacked but the two panoptic mask archives, which the source nests inside a third.
#
# Two kinds of unit, both repeatable without leaving duplicates behind:
#
#   - an image split. Staged in a table of its own, counted against the image info the source
#     publishes for that split, then swapped into coco_images as one partition. A run that dies
#     half way leaves only a staging table, which the next run drops and rebuilds.
#   - an annotation table. Small enough to build whole every time: staged, counted against the
#     number of elements the JSON holds, swapped in with replace_from_staging.
#
# A split already holding the count it should is skipped, so a rerun after an interruption only
# does the work that is missing. COCO_FORCE=1 rebuilds everything.
COCO_BASE="${COCO_BASE:-http://images.cocodataset.org}"
COCO_DOWNLOAD_DIR="${COCO_DOWNLOAD_DIR:-$WORK_DIR/download}"
COCO_SPLITS="${COCO_SPLITS:-val train test unlabeled}"
COCO_FILES="annotations/annotations_trainval2017.zip annotations/image_info_test2017.zip
            annotations/image_info_unlabeled2017.zip annotations/stuff_annotations_trainval2017.zip
            annotations/panoptic_annotations_trainval2017.zip
            zips/val2017.zip zips/train2017.zip zips/test2017.zip zips/unlabeled2017.zip"
ROWS_DIR="$WORK_DIR/rows"

coco_py() { python3 -I "$DATASET_DIR/$1" "${@:2}"; }

# coco_download: every file, complete. `wget -c -P` resumes to the URL's own basename - the
# `-O` form cannot resume and would restart a 20 GB file from zero - and the loop ends when the
# size on disk is the size the server states.
coco_download() {
    local f u want have i
    mkdir -p "$COCO_DOWNLOAD_DIR"
    for f in $COCO_FILES; do
        u="$COCO_BASE/$f"
        want="$(curl -fsSIL --max-time 120 "$u" | sed -n -E 's/^[Cc]ontent-[Ll]ength: *([0-9]+).*/\1/p' | tail -n1)"
        [ -n "$want" ] || die "$f: the server states no size"
        for i in $(seq 1 30); do
            have="$(stat -c %s "$COCO_DOWNLOAD_DIR/$(basename "$f")" 2>/dev/null || echo 0)"
            [ "$have" = "$want" ] && break
            [ "$have" -le "$want" ] || rm -f "$COCO_DOWNLOAD_DIR/$(basename "$f")"
            log "downloading $f ($have of $want bytes)"
            wget -q -c -P "$COCO_DOWNLOAD_DIR" "$u" || sleep 10
        done
        [ "$have" = "$want" ] || die "$f: $have bytes after 30 attempts, the server states $want"
    done
    # The panoptic masks are zips inside the zip.
    if [ ! -s "$COCO_DOWNLOAD_DIR/panoptic/annotations/panoptic_train2017.zip" ]; then
        rm -rf "$COCO_DOWNLOAD_DIR/panoptic"
        unzip -q -o "$COCO_DOWNLOAD_DIR/panoptic_annotations_trainval2017.zip" \
            'annotations/panoptic_train2017.zip' 'annotations/panoptic_val2017.zip' -d "$COCO_DOWNLOAD_DIR/panoptic"
    fi
}

# coco_flatten <kind> <archive basename> <member> <name>
#   -> $ROWS_DIR/<name>.jsonl and $ROWS_DIR/<name>.count
coco_flatten() {
    local kind="$1" zip="$COCO_DOWNLOAD_DIR/$2" member="$3" name="$4"
    mkdir -p "$ROWS_DIR"
    [ -s "$ROWS_DIR/$name.count" ] && [ "${COCO_FORCE:-0}" != 1 ] && return 0
    coco_py flatten.py "$kind" "$zip" "$member" "$ROWS_DIR/$name.count.tmp" > "$ROWS_DIR/$name.jsonl.tmp" \
        || die "$name: could not flatten $member"
    mv "$ROWS_DIR/$name.jsonl.tmp" "$ROWS_DIR/$name.jsonl"
    mv "$ROWS_DIR/$name.count.tmp" "$ROWS_DIR/$name.count"
}
coco_count() { cat "$ROWS_DIR/$1.count"; }

coco_flatten_all() {
    local s
    for s in train val; do
        coco_flatten images     annotations_trainval2017.zip "annotations/instances_${s}2017.json"        "images_$s"
        coco_flatten instances  annotations_trainval2017.zip "annotations/instances_${s}2017.json"        "instances_$s"
        coco_flatten keypoints  annotations_trainval2017.zip "annotations/person_keypoints_${s}2017.json" "keypoints_$s"
        coco_flatten captions   annotations_trainval2017.zip "annotations/captions_${s}2017.json"         "captions_$s"
        coco_flatten stuff      stuff_annotations_trainval2017.zip "annotations/stuff_${s}2017.json"      "stuff_$s"
        coco_flatten panoptic   panoptic_annotations_trainval2017.zip "annotations/panoptic_${s}2017.json" "panoptic_$s"
        coco_flatten panoptic_images panoptic_annotations_trainval2017.zip "annotations/panoptic_${s}2017.json" "panoptic_images_$s"
    done
    coco_flatten images image_info_test2017.zip      annotations/image_info_test2017.json      images_test
    coco_flatten images image_info_test2017.zip      annotations/image_info_test-dev2017.json  images_test_dev
    coco_flatten images image_info_unlabeled2017.zip annotations/image_info_unlabeled2017.json images_unlabeled
    coco_flatten categories annotations_trainval2017.zip       annotations/instances_val2017.json        categories_instances
    coco_flatten categories annotations_trainval2017.zip       annotations/person_keypoints_val2017.json categories_keypoints
    coco_flatten categories stuff_annotations_trainval2017.zip annotations/stuff_val2017.json            categories_stuff
    coco_flatten categories panoptic_annotations_trainval2017.zip annotations/panoptic_val2017.json      categories_panoptic
    coco_flatten licenses   annotations_trainval2017.zip       annotations/instances_val2017.json        licenses
}

# coco_check_columns <table> "<SELECT>": every output column of the SELECT is a column of the table.
# Native matches by name and drops one it does not recognise, so a misspelt alias would load as
# an empty column with no error at all.
coco_check_columns() {
    local t="$1" q="$2" have out unknown
    have="$(ch_query "SELECT name FROM system.columns WHERE database = '$DB' AND table = '$t'")"
    out="$(ch_local --query "DESCRIBE ($q)" --output-format TSV | cut -f1)" || die "$t: the query does not parse"
    [ -n "$out" ] || die "$t: the query describes no columns"
    unknown="$(grep -vxF -f <(printf '%s\n' "$have") <<<"$out" || true)"
    [ -z "$unknown" ] || die "$t: the query produces columns the table does not have: $unknown"
}

# coco_build <table> <expected rows> "<SELECT for clickhouse-local>"
# A whole small table: staged, counted, swapped. The SELECT's column names must be the table's,
# because Native drops a column it does not recognise without a word; so they are checked first.
coco_build() {
    local t="$1" expected="$2" q="$3" s got
    coco_check_columns "$t" "$q"
    s="$(create_staging "$t")"
    local CH_INSERT_ARGS=(--max_memory_usage 20000000000)
    ch_insert_local "$s" "$q" || die "$t: the insert failed"
    got="$(table_rows "$s")"
    [ "$got" = "$expected" ] || die "$t: $got rows staged, the source has $expected; the table is left as it was"
    replace_from_staging "$t" "$s"
    log "$t: $(printf "%'d" "$got") rows"
}

R() { printf "file('%s/%s.jsonl', JSONEachRow, '%s')" "$ROWS_DIR" "$1" "$2"; }
S_IMAGES='id UInt32, file_name String, width UInt16, height UInt16, license UInt8, flickr_url String, coco_url String, date_captured String'
S_INSTANCES='id UInt64, image_id UInt32, category_id UInt8, iscrowd UInt8, area Float64, bbox Array(Float64), polygons Array(Array(Float32)), rle_counts Array(UInt32), rle_size Array(UInt16)'
S_KEYPOINTS='id UInt64, keypoints Array(UInt16), num_keypoints UInt8'
S_CAPTIONS='id UInt32, image_id UInt32, caption String'
S_STUFF='id UInt64, image_id UInt32, category_id UInt8, iscrowd UInt8, area Float64, bbox Array(Float64), rle String, rle_size Array(UInt16)'
S_PANOPTIC='image_id UInt32, file_name String, id UInt32, category_id UInt8, iscrowd UInt8, area UInt32, bbox Array(UInt32)'
S_PANOPTIC_IMAGES='image_id UInt32, file_name String'
S_CATEGORIES='id UInt8, name String, supercategory String, isthing Int8, keypoints Array(String), skeleton Array(Array(UInt8))'
S_LICENSES='id UInt8, name String, url String'

coco_load_annotations() {
    local s n_inst=0 n_kp=0 n_cap=0 n_stuff=0 n_pan=0 n_pimg=0 matched
    for s in train val; do
        n_inst=$((n_inst + $(coco_count "instances_$s")))
        n_kp=$((n_kp + $(coco_count "keypoints_$s")))
        n_cap=$((n_cap + $(coco_count "captions_$s")))
        n_stuff=$((n_stuff + $(coco_count "stuff_$s")))
        n_pan=$((n_pan + $(coco_count "panoptic_$s")))
        n_pimg=$((n_pimg + $(coco_count "panoptic_images_$s")))
    done

    # Every keypoint annotation must be a person instance, or folding them in would lose one.
    matched="$(ch_local --query "
        SELECT count() FROM (SELECT id FROM $(R keypoints_train "$S_KEYPOINTS") UNION ALL SELECT id FROM $(R keypoints_val "$S_KEYPOINTS")) AS k
        WHERE k.id IN (SELECT id FROM $(R instances_train "$S_INSTANCES") WHERE category_id = 1
                       UNION ALL SELECT id FROM $(R instances_val "$S_INSTANCES") WHERE category_id = 1)")"
    [ "$matched" = "$n_kp" ] || die "coco_annotations: $matched of $n_kp keypoint annotations are person instances"

    coco_build coco_annotations "$n_inst" "
        SELECT i.id AS id, i.image_id AS image_id, i.split AS split, i.category_id AS category_id,
               i.iscrowd = 1 AS iscrowd, i.area AS area, i.bbox AS bbox, i.polygons AS polygons,
               i.rle_counts AS rle_counts, i.rle_size AS rle_size,
               k.keypoints AS keypoints, k.num_keypoints AS num_keypoints
        FROM (SELECT *, 'train' AS split FROM $(R instances_train "$S_INSTANCES")
              UNION ALL SELECT *, 'val' AS split FROM $(R instances_val "$S_INSTANCES")) AS i
        LEFT JOIN (SELECT * FROM $(R keypoints_train "$S_KEYPOINTS")
                   UNION ALL SELECT * FROM $(R keypoints_val "$S_KEYPOINTS")) AS k ON k.id = i.id
        SETTINGS join_use_nulls = 0"

    coco_build coco_captions "$n_cap" "
        SELECT id, image_id, 'train' AS split, caption FROM $(R captions_train "$S_CAPTIONS")
        UNION ALL SELECT id, image_id, 'val' AS split, caption FROM $(R captions_val "$S_CAPTIONS")"

    coco_build coco_stuff "$n_stuff" "
        SELECT id, image_id, split, category_id, iscrowd = 1 AS iscrowd, area, bbox, rle, rle_size FROM (
            SELECT *, 'train' AS split FROM $(R stuff_train "$S_STUFF")
            UNION ALL SELECT *, 'val' AS split FROM $(R stuff_val "$S_STUFF"))"

    coco_build coco_panoptic_segments "$n_pan" "
        SELECT image_id, split, id, category_id, iscrowd = 1 AS iscrowd, area, bbox FROM (
            SELECT *, 'train' AS split FROM $(R panoptic_train "$S_PANOPTIC")
            UNION ALL SELECT *, 'val' AS split FROM $(R panoptic_val "$S_PANOPTIC"))"

    # The masks are matched to their image by the file name the panoptic JSON gives each one, so
    # a PNG the JSON does not mention - or the reverse - shows up as a count that does not match.
    local P="$COCO_DOWNLOAD_DIR/panoptic/annotations" CH_INSERT_ARGS=(--max_memory_usage 20000000000)
    coco_build coco_panoptic_masks "$n_pimg" "
        SELECT m.image_id AS image_id, m.split AS split, m.file_name AS file_name, b.raw_blob AS mask
        FROM (SELECT _file AS f, raw_blob FROM file('$P/panoptic_train2017.zip :: panoptic_train2017/*.png', RawBLOB)
              UNION ALL SELECT _file, raw_blob FROM file('$P/panoptic_val2017.zip :: panoptic_val2017/*.png', RawBLOB)) AS b
        INNER JOIN (SELECT *, 'train' AS split FROM $(R panoptic_images_train "$S_PANOPTIC_IMAGES")
                    UNION ALL SELECT *, 'val' AS split FROM $(R panoptic_images_val "$S_PANOPTIC_IMAGES")) AS m
             ON m.file_name = splitByChar('/', b.f)[-1]
        SETTINGS max_block_size = 1024"

    # The person category of the instances vocabulary is the one that carries the keypoint names
    # and skeleton; the instances file lists it without them, person_keypoints with them.
    local n_cat
    n_cat=$(( $(coco_count categories_instances) + $(coco_count categories_stuff) + $(coco_count categories_panoptic) ))
    coco_build coco_categories "$n_cat" "
        SELECT 'instances' AS source, c.id AS id, c.name AS name, c.supercategory AS supercategory,
               toInt8(-1) AS isthing,
               if(length(k.keypoints) > 0, k.keypoints, c.keypoints) AS keypoints,
               if(length(k.skeleton) > 0, k.skeleton, c.skeleton) AS skeleton
        FROM $(R categories_instances "$S_CATEGORIES") AS c
        LEFT JOIN $(R categories_keypoints "$S_CATEGORIES") AS k ON k.id = c.id
        UNION ALL SELECT 'stuff', id, name, supercategory, toInt8(-1), keypoints, skeleton FROM $(R categories_stuff "$S_CATEGORIES")
        UNION ALL SELECT 'panoptic', id, name, supercategory, isthing, keypoints, skeleton FROM $(R categories_panoptic "$S_CATEGORIES")"

    coco_build coco_licenses "$(coco_count licenses)" "SELECT id, name, url FROM $(R licenses "$S_LICENSES")"
}

# coco_load_split <split>
coco_load_split() {
    local split="$1" zip="$COCO_DOWNLOAD_DIR/${1}2017.zip" expected have hdr bad s got q
    expected="$(coco_count "images_$split")"
    have="$(ch_query "SELECT count() FROM \`$DB\`.coco_images WHERE split = '$split'")"
    if [ "$have" = "$expected" ] && [ "${COCO_FORCE:-0}" != 1 ]; then
        log "coco_images: $split already holds its $(printf "%'d" "$expected") images"; return 0
    fi

    # The header of every image: its real format, the size actually in the file, and its colour
    # components. The format is read rather than assumed, because one .jpg of train2017 is a PNG.
    hdr="$ROWS_DIR/headers_$split.tsv"
    if [ ! -s "$hdr" ] || [ "${COCO_FORCE:-0}" = 1 ]; then
        log "coco_images: reading the image headers of $split"
        coco_py image_headers.py "$zip" > "$hdr.tmp" || die "$split: could not read the image headers"
        mv "$hdr.tmp" "$hdr"
    fi
    local H="file('$hdr', TSV, 'file_name String, format String, w UInt16, h UInt16, components UInt8, progressive UInt8')"
    bad="$(ch_local --query "
        SELECT (SELECT count() FROM $H),
               (SELECT countIf(format = 'unknown') FROM $H),
               (SELECT count() FROM $(R "images_$split" "$S_IMAGES") AS m INNER JOIN $H AS h USING (file_name)),
               (SELECT count() FROM $(R "images_$split" "$S_IMAGES") AS m INNER JOIN $H AS h USING (file_name)
                WHERE m.width != h.w OR m.height != h.h)" --output-format TSV)"
    read -r n_files n_unreadable n_matched n_wrong_size <<<"$bad"
    log "coco_images: $split has $n_files images, $expected in its image info, $n_matched matched, $n_unreadable unreadable, $n_wrong_size of the wrong size"
    [ "$n_files" = "$expected" ] && [ "$n_matched" = "$expected" ] && [ "$n_unreadable" = 0 ] && [ "$n_wrong_size" = 0 ] \
        || die "coco_images: $split does not reconcile with its image info; not loading it"

    # test-dev is a subset of test2017, published as its own image info file.
    local dev="SELECT id FROM $(R images_test_dev "$S_IMAGES")"
    [ "$split" = test ] || dev="SELECT toUInt32(0) WHERE 0"
    q="
        SELECT m.id AS id, '$split' AS split, m.id IN ($dev) AS test_dev, m.file_name AS file_name,
               m.width AS width, m.height AS height, m.license AS license,
               m.flickr_url AS flickr_url, m.coco_url AS coco_url,
               parseDateTimeBestEffort(m.date_captured) AS date_captured,
               h.format AS format, h.components AS components, h.progressive = 1 AS progressive,
               b.raw_blob AS image
        FROM (SELECT splitByChar('/', _file)[-1] AS name, raw_blob FROM file('$zip :: ${split}2017/*.jpg', RawBLOB)) AS b
        INNER JOIN $(R "images_$split" "$S_IMAGES") AS m ON m.file_name = b.name
        INNER JOIN $H AS h ON h.file_name = b.name
        SETTINGS max_block_size = 256"
    coco_check_columns coco_images "$q"

    s="$(create_staging coco_images "coco_images_${split}_staging")"
    log "coco_images: loading $split"
    local CH_INSERT_ARGS=(--max_memory_usage 20000000000)
    ch_insert_local "$s" "$q" || die "coco_images: the insert of $split failed; $s is left for the next run to drop"
    got="$(table_rows "$s")"
    [ "$got" = "$expected" ] || die "coco_images: $got images of $split staged, the source has $expected"
    ch_query "ALTER TABLE \`$DB\`.coco_images REPLACE PARTITION '$split' FROM \`$DB\`.\`$s\` $DROP_LIMITS"
    ch_query "DROP TABLE \`$DB\`.\`$s\` $DROP_LIMITS"
    log "coco_images: $split, $(printf "%'d" "$got") images"
}
