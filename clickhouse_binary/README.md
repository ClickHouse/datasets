# ClickHouse binaries — every byte of every release

Every ClickHouse server binary ever packaged, **one row per byte**: 2,532 binaries as of December 2026 — every
release from 1.1.54019 (September 2016) to today, amd64 for all of them and arm64 from 22.x —
1.23 TB of executable and so 1.23 trillion rows. Each byte carries the symbol and the ELF
section it belongs to, so a binary can be drawn as a picture, measured section by section, or
compared with any other release, all in SQL.

| Table | Rows | Description |
|---|---|---|
| `clickhouse_binary_bytes` | 1.23 trillion | one row per byte: `offset`, `byte`, `symbol`, `section` |
| `clickhouse_binary_symbols` | 1.79 billion | one row per symbol: file offset, address, size, type |
| `clickhouse_binary_versions` | 2,532 | one row per binary: source, size, SHA256, symbol totals, ELF metadata |

All three are keyed by `(version_major, version_minor, version_patch, version_addendum, arch)`:
`26.11.9.22` is `(26, 11, 9, 22)`, and a three-part version — `18.14.12`, `1.1.54318` — has
addendum 0. `arch` is `amd64` or `arm64`.

## `clickhouse_binary_bytes`

`offset` runs from 0 to the file's size minus one with no gap, so `count()` of a binary is its size
and its bytes in offset order are the file: `SHA256(groupConcat(char(byte)))` over them, in order,
is `clickhouse_binary_versions.sha256` (the monitor checks exactly that). Each binary is a
partition of its own, so a query for one version reads that version and nothing else.

`section` is the ELF section the byte lies in — `.text`, `.rodata`, `.eh_frame`, `.symtab`... — or
`[ELF header]`, `[program headers]`, `[section headers]` for the structures no section describes,
or empty for alignment padding between sections.

`symbol` is the symbol whose `[offset, offset + size)` covers the byte, as the binary's own symbol
table spells it — mangled; `demangle(symbol)` with `allow_introspection_functions = 1` makes it
readable. It is empty where no symbol covers the byte: headers, padding, unwind and relocation
tables, debug info, and code the symbol table does not name.

**Where symbols overlap, the smallest wins.** Aliases share a range (a C1 and C2 constructor,
`memcpy` and the variant it resolves to), and some tables have big symbols enclosing small ones.
A byte gets the smallest symbol that covers it; among equal ranges a function or object before an
untyped label, global before weak before local, and then the lexicographically smallest name. Every
symbol, chosen or not, is in `clickhouse_binary_symbols`.

## `clickhouse_binary_symbols`

`offset` is the position in the file, comparable with `clickhouse_binary_bytes.offset`; `address`
is the virtual address the symbol table records. `offset` is NULL for symbols that occupy no bytes
of the file — `.bss` and `.tbss` variables, absolute symbols, and the libc functions that the
dynamically linked releases before 20.x imported (`section = '*UND*'`). `type`, `bind` and
`visibility` are ELF's.

**The symbols came to the binary four different ways**, and `clickhouse_binary_versions.symbol_source`
says which:

| `symbol_source` | Releases | What it is |
|---|---|---|
| `symtab` | 1.1.54019 – 1.1.54198 (the 2016 images), 23.8 – 26.10 | the full static symbol table |
| `dynsym` | 1.1.54231 – 23.7 | no `.symtab`, but the binary was linked with `-rdynamic`, so the dynamic table exports most functions — the global ones only, a third to a half of a full table |
| `clickhouse.symbols` | 26.11 on | ClickHouse's own compact table (`src/Common/CompactSymbols.cpp`, decoded here): address, size and name, no type or binding |
| `gnu_debugdata` | — | MiniDebugInfo, an xz-compressed `.symtab`; supported, not yet seen in a release |

So the jump in symbol counts between 23.7 and 23.8 is the build, not the code, and `type`/`bind`
are empty from 26.11.
AArch64 mapping symbols (`$x`, `$d`), which mark where code and data start and outnumber the real
symbols in an arm64 `.symtab`, are left out, as `nm` leaves them out.

## `clickhouse_binary_versions`

Where each binary came from (`source`, `channels`, `package`, `url`, `package_digest`), its
`file_name` (`clickhouse`, or `clickhouse-server` before 1.1.54318), `mtime` (the binary's
timestamp inside the package — the build time, near enough), `file_size` and `sha256`, the
symbol totals, and the ELF metadata: type, machine, entry point, build ID, ClickHouse's own
integrity hash of its code (`clickhouse_hash`), the interpreter and `DT_NEEDED` libraries of the
dynamically linked releases, the `.comment` compiler strings where they survived stripping, and
the section and program header tables in full as `sections` and `segments`. Queries 01 and 07 use
only this table.

## Scope

- **Every version packaged by ClickHouse.** packages.clickhouse.com's live apt repository (stable
  and lts, amd64 and arm64) and its `repo-archive/` — the old repo.yandex.ru tree: stable, lts,
  prestable and testing — provide 2,415 binaries; Docker Hub provides the 111 that apt does not
  have: the 1.1.540xx releases of 2016–2017 that predate the archive (`yandex/clickhouse-server`),
  and image-only rebuilds such as 24.3.6.21 to 24.3.6.42 (`clickhouse/clickhouse-server`), both
  architectures where the image has them. When Docker Hub refuses the loader, as it has since
  2026-12-15, the images come from `mirror.gcr.io`, Google's cache of Hub: the same images by the
  same digests, but only the tags someone has pulled through it, so an image-only rebuild may
  arrive late.
- **The server binary only:** `clickhouse` from `clickhouse-common-static` (or
  `clickhouse-server-base` before it existed), the multi-call executable that is also the client,
  keeper, local and the rest. Not the separate `clickhouse-keeper`, ODBC and library bridges, and
  not the `-dbg` packages.
- **Two builds of one version are one binary.** Three versions — 19.1.15, 19.3.8 and
  21.7.1.7110 — were published twice with different contents; the first listing wins: the live
  repository, then stable, lts, prestable, testing.
- **One package is broken at the source.** `clickhouse-common-static_22.7.5.13_amd64.deb` matches
  the SHA256 its index lists but is truncated (47.9 MB of a declared 268 MB), so that binary comes
  from the `clickhouse/clickhouse-server:22.7.5.13` image instead, and its versions row says so.
- Two test builds with non-numeric versions in the old testing channel (`18.1.0-testing`,
  `18.14.17-low-cardinality-b2b`) are not releases and are left out.
- Other architectures (ppc64le, riscv64, s390x, FreeBSD, macOS) were built in CI but never packaged.

## How it is loaded

Daily, and incrementally: a release is immutable, so each run lists every binary the two sources
have, subtracts the ones `clickhouse_binary_versions` holds, and loads the rest, several at once.
Per binary:

1. download the `.deb` (checked against the index's SHA256) or the image layers (checked against
   their digests), and copy the one binary out;
2. read the ELF (`elfinfo.py`): sections, segments, notes, the symbol table by whichever of the four
   routes applies, and a partition of the whole file into runs of bytes that share one symbol and
   one section;
3. clickhouse-local reads the file as one row per byte (`RowBinary`, `byte UInt8`, with
   `_row_number` as the offset) and labels every byte with an ASOF join against those runs; the
   rows stream into the writer;
4. check: the row count is the file size, an order-sensitive checksum of `(offset, byte)` equals
   the same computed from the file, and the bytes with a symbol are as many as step 2 counted;
5. insert the symbols and check their count;
6. write the versions row — last, because it is the ledger. A binary that died anywhere before it
   has no row, and the next run drops its partition, deletes any symbols it left, and loads it
   again.

## On reuse

ClickHouse is Apache-2.0 licensed, and these are its official release binaries, redistributed
unmodified (bytes, not executables, but the bytes are the whole file). They link third-party
libraries under their own permissive licences; the list is in the ClickHouse repository under
`contrib/`.

## Example queries

Queries 05 to 10 draw pictures, and 10 an animated one: they end in `FORMAT PNG`, so redirect the
client's output to a file, as each one's first comment shows.

| | |
|---|---|
| `01_ten_years_of_binary_size.sql` | file size, code size and symbol count of every minor release |
| `02_the_biggest_functions.sql` | the largest functions and objects of the newest release, demangled |
| `03_one_function_across_releases.sql` | `DB::executeQuery`'s size in every release |
| `04_what_changed_in_a_patch_release.sql` | the functions a patch release added, removed or resized |
| `05_a_binary_by_section.sql` | the newest binary as one picture, coloured by section |
| `06_sections_and_entropy_on_a_hilbert_curve.sql` | the same on a Hilbert curve, brightness by entropy |
| `07_ten_years_of_layout.sql` | one band per minor release, sections to scale — how the build changed |
| `08_every_symbol_on_a_hilbert_curve.sql` | every function and object as a patch of its own |
| `09_two_instruction_sets_by_their_bytes.sql` | x86-64 and AArch64 code told apart by byte frequencies |
| `10_every_release_as_an_animation.sql` | query 08 for every major.minor release from 1.1 to the newest, as an animated PNG |
