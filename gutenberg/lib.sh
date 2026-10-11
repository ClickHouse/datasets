# Project Gutenberg: https://www.gutenberg.org
#
# Their robot policy is blunt and worth reading before changing anything here: "The Project Gutenberg
# website is intended for human users only. Any perceived use of automated tools to access the
# Project Gutenberg website will result in a temporary or permanent block of your IP address."
# https://www.gutenberg.org/policy/robot_access.html
#
# So nothing below touches www.gutenberg.org except the one path they do offer to machines - the RDF
# catalogue feed - and the books come from one of the rsync mirrors they maintain for the purpose.
#
# The mirror holds a book under a directory made from its own digits: 1342 is at 1/3/4/1342/, 84 at
# 8/84/. That means the path is computable and the whole tree never has to be walked - which matters,
# because the collection is about six million files and an rsync that lists it takes minutes of the
# mirror's time before transferring anything. Instead the ids come from the catalogue, the paths are
# computed, and one rsync with --files-from fetches a whole batch over a single connection.

GUTENBERG_CATALOGUE="https://www.gutenberg.org/cache/epub/feeds/rdf-files.tar.bz2"
GUTENBERG_MIRROR="${GUTENBERG_MIRROR:-rsync://rsync.ibiblio.org/gutenberg}"
GUTENBERG_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets; milovidov@clickhouse.com)"
# Books per rsync invocation. One connection per batch, so this trades the mirror's connection count
# against how much is redone when a batch fails.
GUTENBERG_BATCH="${GUTENBERG_BATCH:-500}"

# gutenberg_load_books <table>
# The catalogue is one bz2 of 79,580 RDF files, parsed to JSON by parse-catalogue.py.
#
# The rows written here carry whatever text the table already holds for each book. That is not
# incidental: a book is one row, the version column is retrieved_at, and so a metadata-only row
# written now would be newer than the row with the text in it and would silently erase 40 GB of
# books. So the catalogue is joined to the table's own text on the way in, and a refresh keeps it.
# Nothing is replaced wholesale - ReplacingMergeTree collapses the old row at merge.
gutenberg_load_books() {
    cd "$WORK_DIR"
    local t="$1"
    fetch "$GUTENBERG_CATALOGUE" rdf-files.tar.bz2
    rm -rf rdf && mkdir rdf
    tar xjf rdf-files.tar.bz2 -C rdf || die "could not unpack the catalogue"
    log "parsing $(find rdf -name '*.rdf' | wc -l) catalogue records"
    python3 "$DATASET_DIR/parse-catalogue.py" rdf/cache/epub books.jsonl > /dev/null || die "catalogue parse failed"
    local had; had="$(ch_query "SELECT countIf(text != '') FROM \`$DB\`.\`$t\` FINAL" 2>/dev/null || echo 0)"
    # The insert has to run on the server, because it joins the table's existing text - and the
    # server cannot read this directory. So the parsed catalogue is handed to it through
    # user_files_path, which is the one place a server-side file() is allowed to look.
    local user_files; user_files="$(ch_query "SELECT value FROM system.server_settings WHERE name='user_files_path'")"
    $SUDO install -m 0644 -o clickhouse -g clickhouse books.jsonl "$user_files/gutenberg-books.jsonl" \
        || die "could not stage the catalogue into $user_files" 
    ch_query "INSERT INTO \`$DB\`.\`$t\`
        SELECT
            toUInt32(b.book_id) AS book_id, b.title, b.alt_title,
            b.authors, b.author_years, b.author_pages,
            b.language, b.languages, b.subjects, b.lcc, b.bookshelves, b.type,
            toDate32OrDefault(b.issued, toDate32('1971-01-01')) AS issued,
            b.rights, toUInt32(b.downloads) AS downloads, b.summary, b.credits,
            b.reading_ease, b.formats,
            ifNull(old.filename, '') AS filename,
            ifNull(old.text, '') AS text,
            toUInt32(ifNull(old.header_end, 0)) AS header_end,
            toUInt32(ifNull(old.footer_start, 0)) AS footer_start,
            now() AS retrieved_at
        FROM file('gutenberg-books.jsonl', JSONEachRow,
            'book_id Int64, title String, alt_title String, authors Array(String),
             author_years Array(String), author_pages Array(String), language String,
             languages Array(String), subjects Array(String), lcc Array(String),
             bookshelves Array(String), type String, issued String, rights String,
             downloads Int64, summary String, credits String,
             reading_ease Nullable(Float32), formats Array(String)') AS b
        LEFT JOIN (SELECT book_id, filename, text, header_end, footer_start
                   FROM \`$DB\`.\`$t\` FINAL WHERE text != '') AS old
          ON toUInt32(b.book_id) = old.book_id" >/dev/null
    $SUDO rm -f "$user_files/gutenberg-books.jsonl"
    rm -rf rdf
    log "catalogue: $(ch_query "SELECT count() FROM \`$DB\`.\`$t\` FINAL") books, $had texts carried over"
}

# gutenberg_paths <id> -> the two candidate mirror paths for a book's plain text
# '1342-0.txt' is Gutenberg's UTF-8 edition and is preferred; '1342.txt' is the older one, often
# Latin-1, and is what remains for books that were never regenerated.
gutenberg_paths() {
    python3 -c "
import sys
s = sys.argv[1]
d = '/'.join(s[:-1]) + '/' + s if len(s) > 1 else s
print(f'{d}/{s}-0.txt'); print(f'{d}/{s}.txt')" "$1"
}

# gutenberg_load_text <table>
# Fetches the books whose text is still missing. --files-from keeps each batch to one connection and
# --ignore-missing-args lets an item with no plain text at all - the catalogue lists sound and image
# items too - pass without failing the batch.
gutenberg_load_text() {
    cd "$WORK_DIR"
    local t="$1" limit="${GUTENBERG_BOOKS:-0}" n=0 batch=0
    [ -s books.jsonl ] || die "books.jsonl is missing; the catalogue has to be parsed first"
    ch_query "SELECT book_id FROM \`$DB\`.\`$t\` FINAL WHERE text = '' ORDER BY book_id" > todo.txt
    local total; total="$(wc -l < todo.txt)"
    [ "$total" -gt 0 ] || { log "every catalogued book already has its text"; return 0; }
    [ "$limit" = 0 ] || { head -n "$limit" todo.txt > todo.cut; mv todo.cut todo.txt; total="$(wc -l < todo.txt)"; }
    log "$total books to fetch, $GUTENBERG_BATCH per rsync"
    while [ -s todo.txt ]; do
        head -n "$GUTENBERG_BATCH" todo.txt > batch.txt
        sed -i "1,${GUTENBERG_BATCH}d" todo.txt
        : > files.txt
        while read -r id; do gutenberg_paths "$id" >> files.txt; done < batch.txt
        rm -rf txt && mkdir txt
        rsync -a --ignore-missing-args --files-from=files.txt "$GUTENBERG_MIRROR/" txt/ 2>/dev/null || true
        gutenberg_insert_batch "$t"
        batch=$((batch + 1))
        n="$(ch_query "SELECT countIf(text != '') FROM \`$DB\`.\`$t\` FINAL")"
        log "batch $batch: $n books with text"
    done
}

# gutenberg_insert_batch <table> - writes complete rows for whatever the last rsync landed in txt/
# The row has to carry the metadata as well as the text, because there is no way to add a column
# value to an existing row here. It comes from books.jsonl rather than from the table, so this does
# not read the table it is writing.
gutenberg_insert_batch() {
    local t="$1"
    # -print -quit rather than piping into head: head closes the pipe, find takes SIGPIPE, and the
    # pipeline fails under pipefail - which would silently skip the batch instead of loading it.
    [ -n "$(find txt -name '*.txt' ! -name 'LICENSE.txt' -print -quit)" ] || return 0
    ch_insert_local "$t" "
        WITH raw AS (
            SELECT
                toUInt32(extract(_file, '([0-9]+)')) AS book_id,
                _file AS filename,
                arrayStringConcat(groupArray(line), '\n') AS text
            FROM file('txt/**/*.txt', LineAsString, 'line String')
            WHERE _file NOT LIKE '%LICENSE.txt'
            GROUP BY _file
        ),
        texts AS (
            -- Gutenberg writes the marker both with and without a space after the asterisks:
            -- newer files say '*** START OF THE PROJECT GUTENBERG EBOOK ... ***', older ones
            -- '***START OF THE PROJECT GUTENBERG EBOOK ... ***'. Matching only the spaced form
            -- left 4,983 books - 6.8% of those with text - with both offsets at zero, so a reader
            -- stripping the wrapper kept it. multiSearchFirstPosition takes the leftmost of the
            -- two forms, and 'TH' covers both THE and THIS. Computed here rather than in the
            -- SELECT so each position is found once instead of three times over 40 GB of text.
            SELECT book_id, filename, text,
                   multiSearchFirstPosition(text, ['*** START OF TH', '***START OF TH']) AS start_pos,
                   multiSearchFirstPosition(text, ['*** END OF TH', '***END OF TH']) AS end_pos
            FROM raw
        )
        SELECT
            toUInt32(b.book_id) AS book_id, b.title, b.alt_title,
            b.authors, b.author_years, b.author_pages,
            b.language, b.languages, b.subjects, b.lcc, b.bookshelves, b.type,
            toDate32OrDefault(b.issued, toDate32('1971-01-01')) AS issued,
            b.rights, toUInt32(b.downloads) AS downloads, b.summary, b.credits,
            b.reading_ease, b.formats,
            t.filename,
            t.text,
            -- The work begins after the opening marker's line ends, and ends where the closing
            -- marker begins. Both stay zero for the books that carry no marker at all - a few
            -- hundred of the oldest files start straight into the text.
            toUInt32(if(t.start_pos = 0, 0,
                t.start_pos + position(substring(t.text, t.start_pos), '\n'))) AS header_end,
            toUInt32(t.end_pos) AS footer_start,
            now() AS retrieved_at
        FROM texts AS t
        INNER JOIN file('books.jsonl', JSONEachRow,
            'book_id Int64, title String, alt_title String, authors Array(String),
             author_years Array(String), author_pages Array(String), language String,
             languages Array(String), subjects Array(String), lcc Array(String),
             bookshelves Array(String), type String, issued String, rights String,
             downloads Int64, summary String, credits String,
             reading_ease Nullable(Float32), formats Array(String)') AS b
        ON t.book_id = toUInt32(b.book_id)"
}
