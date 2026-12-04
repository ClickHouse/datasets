# The MNIST family: MNIST, QMNIST and all of NIST SD19's digits, Fashion-MNIST, the three
# Kuzushiji sets and EMNIST - eight tables, 3.4 million images, every one of them stored as raw
# pixels.
#
# Every source file is pinned by MD5. These are datasets that do not change - MNIST's files have
# been the same bytes since 1998 - so a different sum means a corrupt download or a mirror that
# has started serving something else, and either is a reason to stop rather than load. The sums
# are the files as downloaded on 2026-12-03; MNIST's four are also the ones torchvision pins.
#
# A table is the unit, and it is loaded whole: convert.py turns the source files into
# RowBinaryWithNamesAndTypes, that goes into a staging table, and the staging table replaces the
# real one. Running the populate again rebuilds each table rather than appending to it, so an
# interrupted run cannot leave duplicates behind. The largest table, emnist, is 2.26 million rows
# and converts in about 25 seconds.

MNIST_TABLES="${MNIST_TABLES:-mnist qmnist xnist fashion_mnist kmnist kuzushiji49 kuzushiji_kanji emnist}"

# <local name> <md5> <url>
MNIST_SOURCES="
mnist-train-images-idx3-ubyte.gz f68b3c2dcbeaaa9fbdd348bbdeb94873 https://ossci-datasets.s3.amazonaws.com/mnist/train-images-idx3-ubyte.gz
mnist-train-labels-idx1-ubyte.gz d53e105ee54ea40749a09fcbcd1e9432 https://ossci-datasets.s3.amazonaws.com/mnist/train-labels-idx1-ubyte.gz
mnist-t10k-images-idx3-ubyte.gz 9fb629c4189551a2d022fa330f9573f3 https://ossci-datasets.s3.amazonaws.com/mnist/t10k-images-idx3-ubyte.gz
mnist-t10k-labels-idx1-ubyte.gz ec29112dd5afa0611ce80d1b7f02629c https://ossci-datasets.s3.amazonaws.com/mnist/t10k-labels-idx1-ubyte.gz
qmnist-train-images-idx3-ubyte.gz ed72d4157d28c017586c42bc6afe6370 https://raw.githubusercontent.com/facebookresearch/qmnist/master/qmnist-train-images-idx3-ubyte.gz
qmnist-train-labels-idx2-int.gz 0058f8dd561b90ffdd0f734c6a30e5e4 https://raw.githubusercontent.com/facebookresearch/qmnist/master/qmnist-train-labels-idx2-int.gz
qmnist-test-images-idx3-ubyte.gz 1394631089c404de565df7b7aeaf9412 https://raw.githubusercontent.com/facebookresearch/qmnist/master/qmnist-test-images-idx3-ubyte.gz
qmnist-test-labels-idx2-int.gz 5b5b05890a5e13444e108efe57b788aa https://raw.githubusercontent.com/facebookresearch/qmnist/master/qmnist-test-labels-idx2-int.gz
xnist-images-idx3-ubyte.xz 7f124b3b8ab81486c9d8c2749c17f834 https://raw.githubusercontent.com/facebookresearch/qmnist/master/xnist-images-idx3-ubyte.xz
xnist-labels-idx2-int.xz 5ed0e788978e45d4a8bd4b7caec3d79d https://raw.githubusercontent.com/facebookresearch/qmnist/master/xnist-labels-idx2-int.xz
fashion-train-images-idx3-ubyte.gz 8d4fb7e6c68d591d4c3dfef9ec88bf0d http://fashion-mnist.s3-website.eu-central-1.amazonaws.com/train-images-idx3-ubyte.gz
fashion-train-labels-idx1-ubyte.gz 25c81989df183df01b3e8a0aad5dffbe http://fashion-mnist.s3-website.eu-central-1.amazonaws.com/train-labels-idx1-ubyte.gz
fashion-t10k-images-idx3-ubyte.gz bef4ecab320f06d8554ea6380940ec79 http://fashion-mnist.s3-website.eu-central-1.amazonaws.com/t10k-images-idx3-ubyte.gz
fashion-t10k-labels-idx1-ubyte.gz bb300cfdad3c16e7a12a480ee83cd310 http://fashion-mnist.s3-website.eu-central-1.amazonaws.com/t10k-labels-idx1-ubyte.gz
kmnist-train-images-idx3-ubyte.gz bdb82020997e1d708af4cf47b453dcf7 http://codh.rois.ac.jp/kmnist/dataset/kmnist/train-images-idx3-ubyte.gz
kmnist-train-labels-idx1-ubyte.gz e144d726b3acfaa3e44228e80efcd344 http://codh.rois.ac.jp/kmnist/dataset/kmnist/train-labels-idx1-ubyte.gz
kmnist-t10k-images-idx3-ubyte.gz 5c965bf0a639b31b8f53240b1b52f4d7 http://codh.rois.ac.jp/kmnist/dataset/kmnist/t10k-images-idx3-ubyte.gz
kmnist-t10k-labels-idx1-ubyte.gz 7320c461ea6c1c855c0b718fb2a4b134 http://codh.rois.ac.jp/kmnist/dataset/kmnist/t10k-labels-idx1-ubyte.gz
kmnist_classmap.csv 899202f6e8dc29a321ac210a03d0f2f1 http://codh.rois.ac.jp/kmnist/dataset/kmnist/kmnist_classmap.csv
k49-train-imgs.npz 7ac088b20481cf51dcd01ceaab89d821 http://codh.rois.ac.jp/kmnist/dataset/k49/k49-train-imgs.npz
k49-train-labels.npz 44a8e1b893f81e63ff38d73cad420f7a http://codh.rois.ac.jp/kmnist/dataset/k49/k49-train-labels.npz
k49-test-imgs.npz d352e201d846ce6b94f42c990966f374 http://codh.rois.ac.jp/kmnist/dataset/k49/k49-test-imgs.npz
k49-test-labels.npz 4da6f7a62e67a832d5eb1bd85c5ee448 http://codh.rois.ac.jp/kmnist/dataset/k49/k49-test-labels.npz
k49_classmap.csv f7d0d0391f68bdf0fe4cf160ceb85753 http://codh.rois.ac.jp/kmnist/dataset/k49/k49_classmap.csv
kkanji.tar f903b1e3557648b4befbf68040a3eea8 http://codh.rois.ac.jp/kmnist/dataset/kkanji/kkanji.tar
gzip.zip 58c8d27c78d21e728a6bc7b3cc06412e https://biometrics.nist.gov/cs_links/EMNIST/gzip.zip
"

# The downloads are untrusted input and live in a directory of their own; convert.py stays in
# the repository and is handed the path.
MNIST_SRC="$WORK_DIR/src"

# The Kanji PNGs need Pillow, and convert.py runs under `python3 -I`, which ignores both the user
# site-packages and PYTHONPATH. So Pillow is installed into a directory of the dataset's own and
# convert.py is handed it, appending it to sys.path after the standard library.
MNIST_PYLIB="$STATE_DIR/pylib"
mnist_pylib() {
    [ -d "$MNIST_PYLIB/PIL" ] && return 0
    ensure_prereqs python3 pip
    pip3 install -q --target "$MNIST_PYLIB" pillow >&2 || die "could not install Pillow"
}

# mnist_fetch: downloads whatever is missing or does not match its sum.
mnist_fetch() {
    local name md5 url got
    mkdir -p "$MNIST_SRC"
    while read -r name md5 url; do
        [ -n "$name" ] || continue
        if [ -s "$MNIST_SRC/$name" ] && [ "$(md5sum < "$MNIST_SRC/$name" | cut -d' ' -f1)" = "$md5" ]; then
            continue
        fi
        log "downloading $name"
        curl -fsSL --retry 5 --retry-all-errors -m 3600 -o "$MNIST_SRC/$name.part" "$url" \
            || die "$name: download failed from $url"
        got="$(md5sum < "$MNIST_SRC/$name.part" | cut -d' ' -f1)"
        [ "$got" = "$md5" ] || die "$name: MD5 is $got, expected $md5 - the source has changed; refusing to load it"
        mv "$MNIST_SRC/$name.part" "$MNIST_SRC/$name"
    done <<<"$MNIST_SOURCES"
}

# mnist_load <table>
#
# The converter's row count goes to its stderr and the server's to query_log; the two are
# compared before the swap, so a conversion that stopped early cannot replace a good table.
mnist_load() {
    local t="$1" s qid rows said
    s="$(create_staging "$t")"
    qid="mnist-$t-$(date -u +%s%N)"
    if ! python3 -I "$DATASET_DIR/convert.py" "$t" "$MNIST_SRC" "$MNIST_PYLIB" 2> "$WORK_DIR/$t.convert.log" \
        | ch --query_id "$qid" --input_format_skip_unknown_fields 0 \
             --query "INSERT INTO \`$DB\`.\`$s\` FORMAT RowBinaryWithNamesAndTypes"; then
        cat "$WORK_DIR/$t.convert.log" >&2
        die "$t: the conversion or the insert failed"
    fi
    said="$(sed -n -E "s/^$t: ([0-9]+) rows$/\1/p" "$WORK_DIR/$t.convert.log")"
    rows="$(inserted_rows "$qid")"
    [ -n "$said" ] && [ "$rows" = "$said" ] \
        || die "$t: the converter wrote ${said:-nothing} rows and the server took $rows; not swapping"
    replace_from_staging "$t" "$s"
    log "$t: $(printf "%'d" "$rows") images"
}
