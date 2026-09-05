UA='User-Agent: Mozilla/5.0 (X11; Ubuntu; Linux x86_64; rv:84.0) Gecko/20100101 Firefox/84.0'
CHUNK=10000
# crawl_day: crawls the latest complete Tranco list and inserts raw results for today, then computes the processed table.
crawl_day() {
    local d; d="$(today_utc)"
    cd "$WORK_DIR"
    ch_query "SELECT rank, domain FROM \`$DB\`.tranco WHERE date = (SELECT date FROM \`$DB\`.tranco WHERE date >= today() - 10 AND rank > 0 GROUP BY date HAVING count() > 500000 ORDER BY date DESC LIMIT 1) AND NOT startsWith(domain, '-') ORDER BY rank FORMAT TSV" > domains.tsv
    local total; total="$(wc -l < domains.tsv)"
    [ "$total" -gt 100000 ] || die "domain list too short ($total): is the tranco dataset loaded?"
    local done_domains; done_domains="$(ch_query "SELECT count() FROM \`$DB\`.minicrawl WHERE date = '$d'")"
    log "crawling $total domains (already done today: $done_domains)"
    split -l "$CHUNK" -d -a 3 domains.tsv chunk.
    local i=0
    for chunk in chunk.*; do
        i=$((i+1))
        if [ $(( (i - 1) * CHUNK )) -lt "$done_domains" ]; then continue; fi   # resume after the chunks already inserted today
        rm -rf out && mkdir out
        cut -f2 "$chunk" | parallel --jobs 100 --timeout 20 "curl -v -s -S --compressed --max-redirs 10 --max-time 10 -H '$UA' -L 'http://{}' -o 'out/{}.out' 2> 'out/{}.log' || true"
        ch_insert_local minicrawl "
            SELECT toDate('$d') AS date, r.rank, r.domain, ifNull(l.log, '') AS log, ifNull(c.content, '') AS content
            FROM file('$chunk', TSV, 'rank UInt32, domain String') AS r
            LEFT JOIN (SELECT extract(_path, 'out/(.*)\\.log\$') AS domain, raw AS log FROM file('out/*.log', RawBLOB, 'raw String')) AS l ON r.domain = l.domain
            LEFT JOIN (SELECT extract(_path, 'out/(.*)\\.out\$') AS domain, raw AS content FROM file('out/*.out', RawBLOB, 'raw String')) AS c ON r.domain = c.domain
            SETTINGS join_use_nulls = 1, engine_file_skip_empty_files = 1"
        log "chunk $i/$(( (total + CHUNK - 1) / CHUNK )) done"
    done
    rm -rf out chunk.* domains.tsv
    log "processing"
    ch_query "ALTER TABLE \`$DB\`.minicrawl_processed DROP PARTITION '$d'"   # tables are partitioned by day
    sed -e "s/__DB__/\`$DB\`/g" -e "s/__DATE__/$d/g" "$DATASET_DIR/update/process.sql" | ch --max_execution_time 0 --multiquery
}
