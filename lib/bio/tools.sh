# Shared helpers for the sequence datasets (ncbi_virus, genbank, refseq, uniprot, rnacentral, ...).
# Source after lib/common.sh.

# bio_tool <name> -> prints the path of a compiled helper from lib/bio/<name>.c, building it first
# if the binary is missing or older than its source. Built into the state directory, not the
# repository, so a checkout stays clean and every worktree shares one copy.
bio_tool() {
    local name="$1" src bin dir
    src="$REPO_ROOT/lib/bio/$name.c"
    [ -f "$src" ] || die "no such helper: $src"
    dir="$DATASETS_STATE_DIR/bin"
    bin="$dir/$name"
    if [ ! -x "$bin" ] || [ "$src" -nt "$bin" ]; then
        mkdir -p "$dir"
        command -v cc >/dev/null || apt_install gcc
        # $BASHPID, not $$: in a background worker $$ is still the parent's pid, and four workers
        # building at once into one temporary name raced each other (gnomad, 2026-11-27). Loaders
        # that run workers should call bio_tool once before starting them anyway.
        cc -O2 -Wall -o "$bin.tmp.$BASHPID" "$src" || die "could not build $src"
        mv -f "$bin.tmp.$BASHPID" "$bin"
    fi
    echo "$bin"
}

# The User-Agent every NCBI/EBI request here sends. NCBI asks bulk users to identify themselves and
# to use no more than three connections at a time.
BIO_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets; milovidov@clickhouse.com)"

# bio_stream <url> -> the body of <url> on stdout, resumed with HTTP Range when the connection drops.
# Use it instead of curl for any stream that takes more than a few minutes: curl --retry cannot
# resume into a pipe, so a dropped connection ends the load or corrupts the stream (lib/bio/rangecat.py).
bio_stream() { RANGECAT_UA="$BIO_UA" python3 -I "$REPO_ROOT/lib/bio/rangecat.py" "$1"; }

# bio_clear_unit <table> <condition> - delete the rows of one unit before appending it again.
# For loaders that append a unit from staging and write its ledger row afterwards: a run killed
# between the two leaves the unit in the table but not in the ledger, and the next run appends it a
# second time (gnomAD chr19, 2026-11-27). Use it only when the unit leads the sort key, so that the
# count is a primary-key lookup and the normal case - nothing there - costs nothing.
bio_clear_unit() {
    local n
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$1\` WHERE $2")" || die "could not count $1 WHERE $2"
    [ "$n" = 0 ] && return 0
    warn "$1: $n rows WHERE $2 are already there but not in the ledger (an interrupted run); deleting them"
    ch_query "DELETE FROM \`$DB\`.\`$1\` WHERE $2 SETTINGS mutations_sync = 2" || die "could not delete $1 WHERE $2"
}

# bio_head <url> -> "<last-modified epoch>\t<bytes>"; dies if the URL does not answer.
bio_head() {
    local h lm len
    h="$(curl -fsSIL --max-time 120 -A "$BIO_UA" "$1")" || die "could not HEAD $1"
    h="$(awk 'BEGIN{RS="\r?\n\r?\n"} NF{last=$0} END{print last}' <<<"$h")"
    lm="$(grep -i '^last-modified:' <<<"$h" | cut -d' ' -f2- | tr -d '\r')"
    len="$(grep -i '^content-length:' <<<"$h" | tr -d '\r' | awk '{print $2}')"
    [ -n "$lm" ] && [ -n "$len" ] || die "$1: no Last-Modified or Content-Length"
    printf '%s\t%s\n' "$(date -u -d "$lm" +%s)" "$len"
}

# bio_download <url> <dest> <expected bytes>
# Resumable, three connections (NCBI's stated limit). Loops until the size matches.
bio_download() {
    local url="$1" dest="$2" want="$3" tries=0 have
    mkdir -p "$(dirname "$dest")"
    while :; do
        have="$(stat -c %s "$dest" 2>/dev/null || echo 0)"
        [ "$have" = "$want" ] && return 0
        [ "$have" -gt "$want" ] && { warn "$dest is larger than the source says; starting again"; rm -f "$dest"; }
        tries=$((tries + 1))
        [ "$tries" -le 10 ] || die "could not download $url after 10 attempts ($have of $want bytes)"
        # aria2c, not wget: `wget -c -O` silently restarts from byte zero (see the loader traps).
        command -v aria2c >/dev/null || apt_install aria2
        aria2c -q -c -x 3 -s 3 -U "$BIO_UA" -d "$(dirname "$dest")" -o "$(basename "$dest")" "$url" \
            || { warn "aria2c failed on $url (attempt $tries)"; sleep 30; }
    done
}
