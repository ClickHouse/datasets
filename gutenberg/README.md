# Project Gutenberg — every ebook published since 1971, with the full text

Every ebook Project Gutenberg has published since Michael Hart typed in the Declaration of
Independence in 1971 — **79,580 of them** — with what is known about each and, for most, the full
text of the book.

- Source: the [RDF catalogue feed](https://www.gutenberg.org/cache/epub/feeds/rdf-files.tar.bz2) and
  the [rsync mirrors](https://www.gutenberg.org/help/mirroring.html)
- Coverage: the whole catalogue; plain text wherever Gutenberg has one
- Updates: weekly
- License: the texts are public domain in the USA and the catalogue data is explicitly placed in the
  public domain. Each book keeps Gutenberg's own header and license footer — see below.

## One table

| Table | Rows | Description |
|---|---|---|
| `gutenberg_books` | 79,580 | one book: title, authors, subjects, Library of Congress class, Gutenberg's bookshelves, download count, machine-written summary, Flesch reading-ease score — and `text`, the book itself |

Metadata and full text live together deliberately. The texts are about 40 GB and the metadata a few
hundred megabytes, but ClickHouse reads only the columns a query names, so

```sql
SELECT title, downloads FROM gutenberg_books ORDER BY downloads DESC LIMIT 10
```

never touches `text` and costs exactly what it would in a metadata-only table. One table is one
thing to attach and one thing to explain.

## Reading it

```sql
-- the most read books right now
SELECT title, authors[1], downloads FROM gutenberg_books ORDER BY downloads DESC LIMIT 10;

-- eighty thousand books, scanned
SELECT title, countMatches(text, 'whale') AS n FROM gutenberg_books
WHERE position(text, 'whale') > 0 ORDER BY n DESC LIMIT 10;
```

## The header and footer are left in

Gutenberg wraps each work in a header and a license footer. They are not noise: that license is what
permits redistributing the packaged edition, and stripping it changes what a reader is allowed to do
with the result. So the text is the file as the mirror holds it, and `header_end` and `footer_start`
mark where the work itself begins and ends:

```sql
SELECT substring(text, header_end + 1, footer_start - header_end) FROM gutenberg_books WHERE book_id = 1342;
```

Both are zero for the small number of files whose markers do not match Gutenberg's usual wording,
and for catalogue items that have no text at all — the catalogue also lists sound recordings and
images, which is what `type` distinguishes.

## Being a good citizen

Project Gutenberg's [robot policy](https://www.gutenberg.org/policy/robot_access.html) is blunt:

> The Project Gutenberg website is intended for human users only. Any perceived use of automated
> tools to access the Project Gutenberg website will result in a temporary or permanent block of
> your IP address.

So nothing here touches `www.gutenberg.org` except the one path they do offer to machines — the RDF
catalogue feed. The books come from `rsync.ibiblio.org`, one of the mirrors they maintain for this
purpose.

The mirror detail that makes this cheap: a book lives under a directory built from its own digits,
so 1342 is at `1/3/4/1342/` and 84 at `8/84/`. The paths are therefore computable from the catalogue
and **the six-million-file tree never has to be walked**. The first attempt here did walk it and was
still listing after 200 seconds without having transferred a byte. Instead the ids come from the
catalogue, the paths are computed, and one `rsync --files-from` fetches 500 books over a single
connection.

## Notes

- `text` is `CODEC(ZSTD(6))`. Prose compresses far better than the measurement data elsewhere in
  this collection, and this is the one dataset where the codec is worth spending time on.
- A book's row is written twice: once when the catalogue lands, without text, so the table is
  complete and queryable immediately, and once when its text arrives. `ReplacingMergeTree` on
  `book_id` collapses them. Mutations are unavailable on this storage, so the text cannot be added
  to an existing row.
- That ordering has a trap worth knowing if you change the loader: the version column is
  `retrieved_at`, so a metadata-only refresh written *later* would be newer than the row holding the
  text and would erase it. The catalogue load therefore joins the table's existing text on the way
  in and carries it forward.
- `-0.txt` is Gutenberg's UTF-8 edition and is preferred; plain `.txt` is the older, often Latin-1
  file and is what remains for books never regenerated. `filename` records which was taken.
- `authors` includes editors, translators and illustrators, not only the writer. `author_years` and
  `author_pages` are parallel arrays — same index, same person.

```bash
./gutenberg/populate/run.sh                 # catalogue, then every text
GUTENBERG_BOOKS=1000 ./gutenberg/populate/run.sh   # or just the next thousand
```
