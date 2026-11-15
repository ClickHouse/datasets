# Hansard: the official report of what was said in the United Kingdom's parliaments.
#
# https://www.theyworkforyou.com/pwdata/scrapedxml/ - mySociety's scrape of the official
# record. The record itself is Crown copyright under the Open Parliament Licence, which
# requires attribution; see the README.
#
# 52,000 small XML files across nine series, about 20 GB. The cost here is not bytes but
# requests, so the ledger matters more than usual: a re-run fetches only the days that are
# new or that Hansard has revised since.
#
# Hansard is revised after the fact, and the scrape records that as a version letter on the
# file name - debates2015-05-27a.xml, then b when the day was corrected. Only the newest
# letter for a date is loaded; an older one is a file of nothing but redirects, and
# convert.py recognises it by latest="no" and emits nothing.
#
# HANSARD_JOBS is 2, with a pause between files. mySociety is a small charity, this is
# their bandwidth, and they rate-limit rather than just slowing down.

HANSARD_BASE="${HANSARD_BASE:-https://www.theyworkforyou.com/pwdata/scrapedxml}"
HANSARD_JOBS="${HANSARD_JOBS:-2}"
# Seconds to pause after each file. mySociety rate-limits: four workers going flat out
# earned 35 HTTP 503s in a quarter of an hour and eight days that had to be retried.
HANSARD_PAUSE="${HANSARD_PAUSE:-0.3}"
HANSARD_UA="${HANSARD_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
# How many downloads may fail in a row before the run gives up. A 503 here and there is
# mySociety throttling one request and the retry gets it; 50 in a row is the site telling us
# to go away, and continuing just walks the rest of the queue turning every day into a
# warning. The first backfill ended that way on 2026-11-07 - it had loaded Commons and part
# of the Lords, then 503'd through the remaining seven series and stopped with no "done".
HANSARD_MAX_FAILS="${HANSARD_MAX_FAILS:-50}"

hansard_fail_log()     { printf '%s/consecutive-fails' "$WORK_DIR"; }
hansard_blocked_mark() { printf '%s/blocked' "$WORK_DIR"; }

# hansard_note_failure <why> - count it, and raise the marker if they are piling up.
hansard_note_failure() {
    printf 'x\n' >> "$(hansard_fail_log)"
    local n; n="$(wc -c < "$(hansard_fail_log)" 2>/dev/null || echo 0)"
    if [ "$n" -ge "$HANSARD_MAX_FAILS" ]; then
        : > "$(hansard_blocked_mark)"
        warn "$HANSARD_MAX_FAILS downloads failed in a row ($1); stopping the run"
    fi
}

# directory  chamber  filename-prefix
#
# The prefix is not the directory name for four of these - lordspages holds daylord*.xml,
# westminhall holds westminster*.xml - and assuming it was produced nothing but 404s.
hansard_series() {
    cat <<'LIST'
debates      commons                      debates
lordspages   lords                        daylord
westminhall  westminster-hall             westminster
sp           scotland                     sp
ni           northern-ireland             ni
wrans        commons-written-answers      answers
wms          commons-written-statements   ministerial
lordswrans   lords-written-answers        lordswrans
lordswms     lords-written-statements     lordswms
LIST
}

# hansard_index <dir> -> "<date> <version>" for the newest scrape of each date.
hansard_index() {
    curl -fsS --max-time 300 -A "$HANSARD_UA" "$HANSARD_BASE/$1/" \
        | grep -oE 'href="[a-z]+[0-9]{4}-[0-9]{2}-[0-9]{2}[a-z]?\.xml"' \
        | sed -E 's/.*([0-9]{4}-[0-9]{2}-[0-9]{2})([a-z]?)\.xml"/\1 \2/' \
        | sort -k1,1 -k2,2 \
        | awk '{ v[$1] = $2 } END { for (d in v) print d, v[d] }' \
        | sort
}

# hansard_pending <dir> <chamber> <prefix> -> "<dir> <chamber> <prefix> <date> <version>" for
# days not loaded, or loaded at an older scrape version than the site now offers.
hansard_pending() {
    local dir="$1" chamber="$2" prefix="$3"
    join -a1 -1 1 -2 1 -o '0,1.2,2.2' -e '-' \
        <(hansard_index "$dir") \
        <(ch_query "SELECT toString(date), scrape_version FROM \`$DB\`.hansard_files FINAL
                    WHERE chamber = '$chamber' ORDER BY date FORMAT TSV" | tr '\t' ' ' | sort) \
      | awk -v d="$dir" -v c="$chamber" -v p="$prefix" '
            # The two sides spell an unversioned day differently and must be normalised before
            # they are compared. The index gives it as an empty version; hansard_one records it
            # as `a` (the ${ver:-a} below). Comparing the raw values made every unversioned day
            # permanently pending: on 2026-11-09 a resumed backfill was re-fetching Commons days
            # from 2001 that had been loaded two days earlier - about five thousand redundant
            # requests to a small charity before it reached anything actually missing.
            #
            # `-` is what `-e` substitutes for a day the ledger does not have at all AND for a
            # column that is simply not there, and an unversioned index line - `1999-05-12 ` -
            # has one field, not two. So the index side arrives as `-`, never as "", and the
            # first version of this normalisation tested only for "". It cured nothing: it
            # changed the ledger to write `a` where it used to write nothing, which turned a
            # pair that used to match as `-` against `-` into `-` against `a`. Every
            # unversioned day went permanently pending as its ledger row was rewritten, which
            # is why the pending count went 3, then 14, then 12,339 over three days and the
            # loader spent 2026-11-14 re-fetching days it already had.
            #
            # Both sides normalise to `a` now. A day the ledger really is missing still shows
            # `-` on the ledger side and stays pending, which is the case this has to keep.
            { have = ($3 == "-" ? "-" : ($3 == "" ? "a" : $3));
              want = (($2 == "" || $2 == "-") ? "a" : $2);
              if (want != have) print d, c, p, $1, $2 }'
}

# hansard_one <dir> <chamber> <prefix> <date> <version> - fetch a day, load it, record it.
hansard_one() {
    local dir="$1" chamber="$2" prefix="$3" date="$4" ver="$5"
    [ "$ver" = "-" ] && ver=""
    local url xml tsv stats speeches
    url="$HANSARD_BASE/$dir/$prefix$date$ver.xml"
    xml="$WORK_DIR/$chamber-$date.xml"; tsv="$WORK_DIR/$chamber-$date.tsv"
    stats="$WORK_DIR/$chamber-$date.stats"
    [ -e "$(hansard_blocked_mark)" ] && return 1
    curl -fsS --max-time 300 --retry 6 --retry-delay 15 --retry-all-errors \
         -A "$HANSARD_UA" -o "$xml" "$url" \
        || { rm -f "$xml"; warn "$chamber $date: download failed"
             hansard_note_failure "the latest was $chamber $date"; return 1; }
    : > "$(hansard_fail_log)"
    sleep "$HANSARD_PAUSE"
    python3 "$DATASET_DIR/convert.py" "$chamber" "$date" "${ver:-a}" < "$xml" > "$tsv" 2>"$stats" \
        || { rm -f "$xml" "$tsv" "$stats"; warn "$chamber $date: parse failed"; return 1; }
    speeches="$(sed -nE 's/.*speeches=([0-9]+).*/\1/p' "$stats")"
    rm -f "$xml" "$stats"

    if [ "${speeches:-0}" -gt 0 ]; then
        # The day's rows go before the day's rows arrive. This is reached for a day that is
        # already loaded whenever the site offers a newer scrape version - and it was reached
        # for days that were not stale at all until 2026-11-09, when the pending calculation
        # compared an unversioned day's `` against the `a` the ledger records and made every
        # one of them permanently pending. hansard_speeches is a plain MergeTree, so each of
        # those re-fetches appended a second copy in silence: 12,946 days and 2,446,102 rows
        # of it by 2026-11-14, against a ledger that records one load per day and so agreed
        # with nothing. chamber and date lead the sort key, so this reads one day's granules.
        # mutations_sync 0: the mutation has to be *created* before the insert, not finished.
        # A lightweight delete applies to the parts that exist when it is created and leaves
        # later ones alone, so the rows written a second later are safe from it - and waiting
        # for each one serialises the whole re-scrape. Measured on 2026-11-14, when
        # TheyWorkForYou reissued 12,328 days at once: three days a minute with the wait,
        # which is sixty-eight hours, against two a second without it.
        ch_query "DELETE FROM \`$DB\`.hansard_speeches
                  WHERE chamber = '$chamber' AND date = '$date'" --mutations_sync 0 >/dev/null \
            || { rm -f "$tsv"; warn "$chamber $date: could not clear the previous copy"; return 1; }
        ch --query "INSERT INTO \`$DB\`.hansard_speeches FORMAT TSV" < "$tsv" \
            || { rm -f "$tsv"; warn "$chamber $date: insert failed"; return 1; }
    fi
    rm -f "$tsv"
    # Recorded even when the day had nothing in it, so that it is not fetched again.
    ch_query "INSERT INTO \`$DB\`.hansard_files (chamber, date, scrape_version, speeches)
              VALUES ('$chamber', '$date', '${ver:-a}', ${speeches:-0})"
}

# hansard_backfill [<limit>] - every pending day of every series, HANSARD_JOBS at a time.
hansard_backfill() {
    local limit="${1:-0}" list dir chamber prefix
    list="$WORK_DIR/pending.txt"; mkdir -p "$WORK_DIR"; : > "$list"
    rm -f "$(hansard_blocked_mark)" "$(hansard_fail_log)"
    while read -r dir chamber prefix; do
        [ -n "$chamber" ] || continue
        if [ -n "${HANSARD_ONLY:-}" ]; then grep -qw -- "$chamber" <<<"$HANSARD_ONLY" || continue; fi
        hansard_pending "$dir" "$chamber" "$prefix" >> "$list" || warn "$chamber: could not list"
    done < <(hansard_series)
    # `shuf | head` closes the pipe early and shuf takes SIGPIPE for it, which under
    # pipefail would end the run; shuf -n does the same job in one process.
    [ "$limit" -gt 0 ] && { shuf -n "$limit" "$list" > "$list.cut"; mv "$list.cut" "$list"; }
    log "$(grep -c . "$list" || echo 0) day(s) to load, $HANSARD_JOBS at a time"
    [ -s "$list" ] || return 0
    export DATASETS_NO_LOCK=1
    xargs -P "$HANSARD_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --day < "$list" || true
    log "$(table_rows hansard_speeches) speeches from $(ch_query \
        "SELECT count() FROM \`$DB\`.hansard_files FINAL") sitting day(s)"
    if [ -e "$(hansard_blocked_mark)" ]; then
        rm -f "$(hansard_blocked_mark)" "$(hansard_fail_log)"
        die "mySociety stopped serving us part-way through. What is loaded is recorded and
     the rest is untouched; re-run later to continue - do not raise HANSARD_JOBS."
    fi
    rm -f "$(hansard_fail_log)"
    log "done"
}
