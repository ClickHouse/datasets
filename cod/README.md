# cod — the Crystallography Open Database, every measured crystal structure as a row and as a CIF

The [Crystallography Open Database](https://www.crystallography.net/cod/) (COD) is the open
collection of experimentally determined crystal structures: organic, inorganic and metal-organic
compounds and minerals, from X-ray, neutron and electron diffraction, contributed by journals (IUCr,
RSC, ACS, Elsevier and others), by the American Mineralogist Crystal Structure Database, and by
crystallographers directly. It started in 2003 from a call on the Usenet group sci.crystallography
and is curated at Vilnius University. It is the open counterpart to the commercial CSD and ICSD.

- Source: COD's rsync server, `rsync://www.crystallography.net/cif/` - the documented mirroring
  route
- Coverage: every CIF in the tree - 535,257 files, 118.4 GB, on 2026-11-29
- Updates: weekly (Tuesday 04:00 UTC), incremental by file
- Licence: **CC0**. COD: "All data in the COD and the database itself are dedicated to the public
  domain and licensed under the CC0 License. Users of the data should acknowledge the original
  authors of the structural data." (Older file headers still carry the earlier wording, "may be
  used within the scientific community so long as proper attribution is given to the journal
  article"; the CC0 dedication supersedes it.)

## Table

| Table | Rows | Description |
|---|---|---|
| `cod_structures` | ~535 k | one row per CIF: publication, formula, elements, mineral name, cell, space group, experiment, R factors, and `cif`, the file byte for byte |

`cod_id` opens at `https://www.crystallography.net/cod/<cod_id>.html`; the file is
`https://www.crystallography.net/cod/<cod_id>.cif`. The leading digit of the id roughly says where an entry came from (COD assigns ranges per source:
9xxxxxx is the American Mineralogist Crystal Structure Database, 1xxxxxx and 2xxxxxx are journal
imports, 3xxxxxx prepublication deposits, and so on); `journal` is the reliable field.

**Values.** CIF numbers carry their standard uncertainty in brackets (`7.8783(2)`); the columns
hold the value and drop the bracket - it is in `cif`. `?` and `.` (unknown / not applicable) are
NULL or empty. Columns with a CIF 1.0 synonym read either name. `r_factor` and `wr_factor` are
fractions as CIF writes them (0.0584 is 5.84%). Everything not in a column - atom coordinates,
displacement parameters, bond geometry, the embedded reflection data of recent files - is in
`cif` (`queries/06_atoms_from_the_cif.sql` reads bond lengths out of it).

## How it is loaded

**Why rsync.** COD's HTTP archives (`/archives/cod.zip`, `cod-cifs-mysql.{zip,tgz,txz}`, 17-25 GB)
were last built on 2025-02-09 (`LAST_RELEASE.txt`: SVN revision 297631) and a failed release
script since (`release.log`: `PERL5LIB: unbound variable`) has left them there; the per-entry
`/cod/<id>.cif` route is 535 k HTTP requests. The rsync tree is current and is what COD documents
for mirrors. The SQL dump inside `cod-cifs-mysql.*` is the same stale snapshot. The search
endpoint (`/cod/result.php?format=csv`) answers queries but not a bulk export, and COD's HTTPS port
reset our connections intermittently on 2026-11-29.

**The full build** cuts the tree into its 73 second-level directories (`1/00` = ids
1000000-1009999, up to 10,000 files, the largest 4.2 GB), rsyncs one at a time per worker
(`COD_JOBS`, default 2), parses it with `parse_cif.py` - a small CIF 1.1 tokenizer, no
dependencies - straight into a staging table, counts it against the listing, records it in a ledger
and deletes the local copy. The disk never holds more than two directories. When all are in, the
total is checked against the listing and the staging table is swapped in. One rsync stream ran at
**~3.5 MB/s** on 2026-11-29, so the 118 GB take **~5-9 h**; parsing is far faster than that.

**The weekly update** lists the tree (2-3 minutes, one connection), compares each file's size and
mtime with the table's `file_size` and `file_mtime`, fetches only the files that differ (`rsync
--files-from`), and builds the new table server-side: everything unchanged copied from the current
table, plus the re-parsed files, minus files that left the tree. More than 50,000 changed files
(`COD_FULL_THRESHOLD`) runs the full build instead. About 5,000 files changed between March and
November 2026.

Measured size: 535,257 rows; `cif` is 118.4 GB uncompressed (median file 13 kB) and stored with
ZSTD(3).

## What is not here

- **Predicted structures** (`pcod-cif`, the Predicted COD) - computed, not measured; a separate
  rsync module, not loaded.
- **Structure factors** (`hkl`, the Fobs CIFs) - a separate rsync module; `fobs_code` says which
  entries have them. Not loaded. Many recent CIFs embed their reflections anyway (in `cif`).
- **COD's own SQL metadata** (the `data` table behind the search: curated flags such as
  `status = 'retracted'` and `method = 'theoretical'`) - only in the stale 2025 dump. The CIF
  carries `_cod_duplicate_entry` (`duplicate_of`); entries COD has retracted or flagged are in the
  tree like any other unless COD removes the file.

## Traps found

- Files are not all ASCII: author names and titles come in UTF-8 and in Latin-1. The parser
  reads bytes as Latin-1 and writes them back unchanged, so `cif` is byte-exact
  (`length(cif) = file_size`, checked by the monitor) and text columns hold whatever the file held.
- `rsync --list-only` prints mtimes in the client's local time zone; the loader runs it with
  `TZ=UTC` so the listing and the files' own mtimes compare.
- The file tree's mtimes were reset on 2026-02-05 (530,692 files carry that date), so
  `file_mtime` is not a deposition date; `svn_date` (from the `$Date$` header) is the date of
  the last commit to the file, and `year` is the publication year.
- A text field (`;` ... `;`) can hold anything, including lines that look like tags or `loop_`;
  the tokenizer skips over it by searching for the closing `\n;` rather than reading line by line,
  which also keeps 60 MB files with embedded reflection data fast.
