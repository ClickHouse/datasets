# HathiTrust — every volume in the digital library, and whether you may read it

19,786,832 volumes scanned from the collections of research libraries — 9.78 million distinct
catalogue records, most of them digitised by Google from the shelves of Michigan, California,
Harvard, the New York Public Library and dozens more — each with its bibliographic summary and
its **copyright determination**: whether the full text is open to read, under what rights, and
why. 8.32 million volumes are open.

[HathiTrust](https://www.hathitrust.org/) is the partnership of research libraries that holds and
preserves those scans. The rights determinations are its own work — part automatic, from the
publication date and place in the catalogue record, and part the result of years of manual
copyright review — and this is the most complete public statement of what is in the public
domain among books printed in the last two centuries.

## Where it comes from

The monthly full [Hathifile](https://www.hathitrust.org/member-libraries/resources-for-librarians/data-resources/hathifiles/),
`hathi_full_<YYYYMMDD>.txt.gz`: 1.2 GB of gzip, one tab-separated line per volume, 26 columns.
HathiTrust writes one on the first of every month and lists it in
[`hathi_file_list.json`](https://www.hathitrust.org/files/hathifiles/hathi_file_list.json).

**Only the full files.** HathiTrust also writes a daily file of the records that changed, but it
carries changes, not withdrawals, so a table built from them would keep volumes the library no
longer has. The table is therefore up to a month behind the library.

**Not the text.** This is the catalogue and the rights. The scans themselves are read at
`https://babel.hathitrust.org/cgi/pt?id=<htid>`; bulk text for research is a separate,
application-based programme (the HathiTrust Research Center).

## License

HathiTrust's [Metadata Sharing and Use Policy](https://www.hathitrust.org/the-collection/terms-conditions/metadata-sharing-and-use-policy/):
independent users and third parties "are free to harvest (for example, through our OAI feed or the
HathiFiles), modify and/or redistribute the metadata", and whatever HathiTrust itself contributes
is dedicated to the public domain under CC0. The bibliographic fields come from the contributing
libraries' catalogues.

## Tables

| Table | Rows | Description |
|---|---|---|
| `hathitrust_volumes` | 19,786,832 | one row per volume (`htid`) |
| `hathitrust_snapshots` | one per load | which monthly file the table came from |

1.1 GiB compressed, as of the 2026-11-01 file.


Column names are HathiTrust's own, so its
[field descriptions](https://www.hathitrust.org/member-libraries/resources-for-librarians/data-resources/hathifiles/hathifiles-description/)
apply. Four are converted rather than copied: `oclc_num`, `isbn`, `issn` and `lccn` are arrays
(the file packs several into one comma-separated field), `rights_timestamp` is a `DateTime`,
`us_gov_doc_flag` a `Bool`, and `rights_date_used` a `UInt16`.

## Things to know before you count

- **A row is a volume, not a book.** A twelve-volume encyclopaedia is twelve rows, and a journal is
  a row per bound volume or year, all sharing `ht_bib_key` and told apart by `description`. The same
  book scanned at two libraries is two rows with two `ht_bib_key`s, usually linked by `oclc_num`.
  Count `uniqExact(ht_bib_key)` for records and `uniqExact(oclc_num[1])` for something closer to
  works.
- **`access` is the answer for a reader in the United States.** `allow` means the full text can be
  read; `deny` that only search is available. `rights` says why: `pd` public domain everywhere,
  `pdus` in the US only (so closed to readers elsewhere), `ic` in copyright, `und` undetermined,
  `op` out of print and brittle, the `cc-*` codes Creative Commons licenses chosen by rights
  holders. `rights_reason_code` says how the determination was made — `bib` from the catalogue
  record's dates, `crms` by HathiTrust's copyright reviewers, `ren` from renewal research, `con` by
  contract with the rights holder.
- **`rights_date_used` is the year the rights decision rests on** — normally the publication date,
  for a serial the date of that volume — and 9999 when there was none to use (1.49 million
  volumes). It is not the same thing as the publication year in `imprint`, which is transcribed text.
- **The bibliographic fields are as the libraries catalogued them.** HathiTrust does not edit them,
  so the same work is spelt, punctuated and dated differently by different contributors. `title` and
  `imprint` carry MARC's punctuation (`Slovenské vysťahovalectvo / Zost. ...`).
- **`digitization_agent_code` says who scanned it**: `google` for most, `ia` for the Internet
  Archive, otherwise the library itself. `access_profile_code` = `google` marks the Google scans
  whose full-book download is restricted even when they are open to read.

## How it is kept up to date

The update runs daily at 08:40 UTC, reads the file list, and stops unless there is a full file not
yet in `hathitrust_snapshots`. Then it checks `hathi_field_list.txt` against the 26 columns it
expects — the read is positional, so an added column would otherwise shift every value after it —
downloads, loads a staging table (about twenty seconds of parsing), refuses to go on if the file has
fewer than 95% of the volumes already in the table, and swaps.

## Example queries

`queries/` has the share of each publication year that is open to read — 99.9% of 1930,
30% of 1931, the US copyright line in 2026 — the libraries that contributed most and how much of each is open, how the
copyright review changed what can be read, and the books scanned at the most libraries.
