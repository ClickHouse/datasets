# Debian binaries — every file of every package, bytes included

Every binary package of Debian unstable for amd64: **79,642 `.deb`s**, 166.7 GB as published and
about 740 GB installed. Every member of every `.deb` is a row — each file with its contents,
and each directory, symlink and device node with its metadata — so the
whole distribution can be queried as data: grep machine code, read ELF headers, find every
setuid program, hash-match a file against everything Debian ships, or read every maintainer
script that runs as root at install time.

Beside unstable, the same two tables hold **every stable release**, 1.1 buzz (1996) to 13 trixie
(2025), with a `release` column, so a program, a file or a whole layout can be followed across
thirty years - see [The stable releases](#the-stable-releases).

It is the companion of [debian](../debian/), which is the **source** of the same suite, one row per
line. `source` and `source_version` here are the key of `debian_packages` there, so a binary
joins to the code it was built from.

## Tables

| Table | Rows | Description |
|---|---|---|
| `debian_binary_files` | 12,257,400 | one row per tar member of every `.deb`, with `content` |
| `debian_binary_packages` | 79,642 | one row per `.deb`, from the `Packages` index, with totals from the files |
| `debian_binary_release_files` | 66,013,713 | the same as `debian_binary_files`, for each of the eighteen stable releases |
| `debian_binary_release_packages` | 490,004 | the same as `debian_binary_packages`, with `release`, `release_version`, `release_date` |
| `debian_binary_elf` and seven more | | every ELF object of sid and of the releases read apart - see [The ELF tables](#the-elf-tables) |

As loaded on 2026-12-02: 9.78 million regular files, 1.84 million directories, 631 thousand
symlinks and 8 thousand hard links. **565 GiB of file content, 198 GiB on disk.** 197 thousand ELF
objects, and 164 files installed setuid or setgid. Eight files are over 1 GiB and were cut (see
below): ROCm and CUDA libraries, `0ad-data`'s 3.3 GiB `public.zip`, `qgis-api-doc`'s help file,
and `unidic-mecab`'s 3.5 GiB `matrix.def`.

## `debian_binary_files`

A `.deb` is an `ar` archive of two tarballs, and both are here:

| `member` | What it is | `path` looks like |
|---|---|---|
| `data` | what dpkg installs | `/usr/bin/sudo`, as `dpkg -L` prints it |
| `control` | the package's metadata and maintainer scripts | `postinst`, `md5sums`, `shlibs`, `triggers` |

`type` is `file`, `directory`, `symlink`, `hardlink`, `char`, `block` or `fifo`. `mode` is the
permission bits exactly as the tar records them, setuid, setgid and sticky included; `owner_name`,
`group_name`, `uid` and `gid` likewise, and `link_target` for links. `mtime` is what the build
recorded, which for a reproducible build is the changelog date rather than the build time.

`content` is the file's bytes, for regular files only. **It is cut at 1 GiB** — 2^30 bytes,
ClickHouse's `format_binary_max_string_size`, the longest String the insert format will carry. A
file longer than that keeps its first gibibyte. `size` is always the real size and `sha256` the hash
of the **whole** file, so:

- `size > length(content)` finds the cut files, and `length(content)` reads only the string
  offsets, not the bytes;
- `sha256` identifies a file whether or not it was cut. It is the raw 32 bytes, comparable with
  `SHA256(content)`; `hex(sha256)` is the form `sha256sum` prints.

`head` is the first 64 bytes of `content`, stored separately so that classifying files does not
mean reading the archive. 64 bytes is exactly an ELF64 header: `startsWith(head, '\x7fELF')` finds
every ELF object, and the class, type and machine fields are at fixed offsets within it (see
`queries/02`). `startsWith(head, '#!')` finds the scripts.

## `debian_binary_packages`

The `Packages` index — the list apt works from — one row per `.deb`. Its long `description` is
joined in from `i18n/Translation-en`, because the index itself carries only the one-line `synopsis`.
Relationship fields (`depends`, `pre_depends`, `recommends`, …) keep each top-level element as
written, alternatives and version constraints included: `default-mta | mail-transport-agent` is one
element. Every index field without a column of its own is in `extra`, verbatim.

`deb_members`, `entries`, `files`, `bytes` and `truncated_files` come from reading the `.deb`, so a
package whose download failed has zero there, and the monitor counts those.

### The key is (package, version, architecture)

`architecture` is `amd64` or `all`. A binary can be in sid at two versions at once while a
transition is half done — 926 (package, architecture) pairs on 2026-12-01 — exactly as a source
package can.

Architecture-independent packages are listed in `binary-amd64/Packages` **and** in
`binary-all/Packages` (38,081 of 38,883 on that day), and 802 are only in the second. Both are
read, and the `.deb`'s pool path decides what is the same package, so each is here once.

## The stable releases

`debian_binary_release_files` and `debian_binary_release_packages` have the columns of the sid
tables with `release` in front: it is the partition and the start of the key. The package table
also has `release_version` ('1.1' ... '6.0', then '7' ... '13') and `release_date`, the day x.0
came out. Sort by the date; the versions do not sort.

| | Releases | Architecture | From |
|---|---|---|---|
| 1.1 buzz to 3.1 sarge | 1996-2005 | i386 | archive.debian.org |
| 4.0 etch to 11 bullseye | 2007-2021 | amd64 | archive.debian.org |
| 12 bookworm, 13 trixie | 2023, 2025 | amd64 | deb.debian.org |

- **One architecture per release, the PC one**, plus `all`: i386 until sarge, amd64 from etch, the
  first release that had it.
- **Each release as it was left**: the last point release of an archived release, the current
  point release of bookworm and trixie. Not the security archive, -updates or backports.
- **All components** each release had: main, contrib and non-free, and non-free-firmware from
  bookworm. Not non-US, the separate archive of cryptography that potato to sarge shipped beside.
- **What the archive lost is missing**: 38 of buzz's 474 `.deb`s (manpages, procmail and others)
  are listed in its index and no longer on archive.debian.org. Their package rows say
  `entries = 0`.

The old releases needed reading with care:

- Half of buzz's `.deb`s are in the **0.939000 format**, dpkg's own until mid-1996: two lines of
  text and two gzipped tarballs back to back, no `ar`. They are read into the same rows, and
  `deb_members` says `['0.939000', 'control.tar.gz', 'data.tar.gz']`.
- The indexes before sarge (2005) have **no SHA256**. Those `.deb`s are checked against the
  index's MD5sum, and `deb_sha256` is the SHA256 measured while downloading.
- **Field names** in the 1990s indexes are any case (buzz writes `filename:`), and rex and bo keep
  the Debian revision in a field of its own (`Version: 1.9`, `Revision: 11`). The version stored is
  `1.9-11`, the way dpkg joined them.
- **A path can be in a `.deb` twice.** potato's `maelstrom` and `xcontrib` list every entry of
  their `data.tar` twice (`tar tv` shows it), so their 130 rows are there twice, as in the archive.
  They are the only such `.deb`s in the eighteen releases; a uniqueness check on the key has to
  allow for them.
- buzz and rex name their `.deb`s by where they were on the 1996 FTP site (`Debian-1.1/...`);
  `filename` is the path they can be fetched at today.

As loaded on 2026-12-06: 490,004 `.deb`s, 66,013,713 entries, 622 GiB of `.deb`s, 740 GiB on disk.
Each release is larger than the one before: trixie has 148 times buzz's `.deb`s and nearly 300
times its entries.

| Release | Date | `.deb`s | Entries | `.deb` bytes |
|---|---|---:|---:|---:|
| 1.1 buzz | 1996-06-17 | 474 | 35,142 | 139.42 MiB |
| 1.2 rex | 1996-12-12 | 738 | 60,392 | 230.65 MiB |
| 1.3 bo | 1997-06-05 | 1,126 | 143,654 | 399.09 MiB |
| 2.0 hamm | 1998-07-24 | 1,852 | 227,557 | 739.53 MiB |
| 2.1 slink | 1999-03-09 | 2,664 | 289,143 | 1.10 GiB |
| 2.2 potato | 2000-08-15 | 4,305 | 467,336 | 1.76 GiB |
| 3.0 woody | 2002-07-19 | 8,747 | 1,047,029 | 4.14 GiB |
| 3.1 sarge | 2005-06-06 | 15,657 | 1,863,694 | 8.67 GiB |
| 4.0 etch | 2007-04-08 | 18,139 | 2,404,344 | 13.22 GiB |
| 5.0 lenny | 2009-02-14 | 22,578 | 2,953,317 | 20.28 GiB |
| 6.0 squeeze | 2011-02-06 | 28,623 | 3,594,371 | 33.41 GiB |
| 7 wheezy | 2013-05-04 | 36,596 | 4,559,592 | 44.45 GiB |
| 8 jessie | 2015-04-25 | 43,382 | 5,639,993 | 58.26 GiB |
| 9 stretch | 2017-06-17 | 52,051 | 6,566,392 | 60.57 GiB |
| 10 buster | 2019-07-06 | 58,369 | 7,904,615 | 71.93 GiB |
| 11 bullseye | 2021-08-14 | 59,924 | 8,655,061 | 84.93 GiB |
| 12 bookworm | 2023-06-10 | 64,861 | 9,310,992 | 97.20 GiB |
| 13 trixie | 2025-08-09 | 69,918 | 10,291,089 | 120.64 GiB |

A file unchanged between releases has the same `sha256` in each, so a diff between two releases
is a join on `(path, sha256)`, and the ELF tables describe the releases' objects as well as sid's.

An archived release does not change: after its first load, the weekly run downloads its index and
finds the fingerprint unchanged. bookworm and trixie are reloaded after a point release, their
partitions only. `lib/run.sh debian_binary releases` runs the releases alone;
`DEB_RELEASES_ONLY="buzz rex"` limits it to some.

## The ELF tables

Every ELF object in the archive, read apart: what `readelf -h -S -l -d -s -n -V`, `checksec` and the
first DIE of each DWARF unit would say, in eight tables. The objects are every ELF file in
`debian_binary_files`, every ELF member of a static library (`.a`), and every compressed kernel
module (`.ko.xz`), decompressed.

| Table | Rows | One row per |
|---|---|---|
| `debian_binary_elf` | 8,042,502 | ELF object, with the header, dynamic-linking and hardening facts as columns |
| `debian_binary_elf_sections` | 480,444,899 | section header |
| `debian_binary_elf_segments` | 7,831,344 | program header, with the sections inside it |
| `debian_binary_elf_dynamic` | 23,768,502 | dynamic section entry |
| `debian_binary_elf_symbols` | 1,807,165,520 | symbol of `.dynsym` or `.symtab`, with its size and GNU version |
| `debian_binary_elf_notes` | 3,459,109 | ELF note: build IDs, ABI tags, GNU properties, USDT probes, ... |
| `debian_binary_elf_dwarf_units` | 3,671,550 | DWARF compile unit: source file, directory, compiler and flags, language |
| `debian_binary_archive_members` | 12,136,940 | member of a `.a`, or the payload of a `.ko.xz` |

**Keyed by content.** `sha256` is the SHA-256 of the object's bytes. For a file it equals
`debian_binary_files.sha256`, and for an archive member or a decompressed module it equals
`debian_binary_archive_members.sha256`. Identical bytes are one object, however many packages ship
them. From a package to its objects:

```sql
SELECT f.path, e.type, e.soname, e.needed, e.relro, e.pie
FROM debian_binary_files AS f INNER JOIN debian_binary_elf AS e USING (sha256)
WHERE f.package = 'coreutils' AND f.member = 'data'
```

**`error`** is empty when the whole object was read. Otherwise it says what was not, and the
object's rows hold everything read before that point. Most errors are DWARF that pyelftools cannot
relocate. It applies a `.o` file's debug relocations itself, and knows how for only some machines
(not AMDGPU, RISC-V, LoongArch or PPC64, for example). Those objects are complete except in
`debian_binary_elf_dwarf_units`.

Rebuilt over sid and the eighteen releases, 2026-12-08:
- **Objects.** There are 8,042,502 distinct objects: 1,350,748 distinct ELF files, plus the
  members of 145,628 distinct static libraries and 28,626 kernel modules. Together they hold
  1.81 billion symbols and 30.3 GiB on disk. (sid alone, on 2026-12-03, was 1,565,379 objects.)
- **DWARF.** 485,524 objects (6.0%) have DWARF that could not be relocated, almost all RISC-V and
  AMDGPU `.o` files.
- **Other errors.** 8,578 objects (0.11%) have some other error. 8,151 of them are Guile's
  compiled `.go` files, which are ELF containers with a dynamic section of Guile's own design; 350
  are LLVM `.note.llvm.cgmdinfo` notes that run past their section.
- **Time.** 26 objects ran out of their 300 seconds.
- **Duration.** About 10 h of parsing at eight chunks at a time, then 16 h to swap the eight
  tables in: their parts are packed, one object each on R2, and still move at about 12 s apiece.

### Read without being trusted

These are the bytes of 80,000 packages from thousands of upstreams, and ELF parsers are a
well-worn attack surface: binutils' `readelf` and libbfd have had dozens of memory-safety CVEs
from crafted files. So:

- **The parser is memory-safe.** It is [pyelftools](https://github.com/eliben/pyelftools), pure
  Python, pinned to 0.33 by the wheel's SHA-256 and installed into a directory of its own. The
  `ar`, note, `.comment`, debug-link and Go build-info readers are a few lines of bounds-checked
  slicing each (`elf_meta.py`). A hostile file can raise an exception or use up its time; it
  cannot corrupt memory. The one native decoder is liblzma, for `.ko.xz`, with a memory limit
  and a cap on the output.
- **Nothing is executed.** There is no `ldd`, which runs the program's interpreter, and no
  `readelf` or `file`.
- **The parser runs in a sandbox.** It runs under bubblewrap:
  - new user, network, PID, IPC, UTS and mount namespaces, no capabilities, and no way to make
    namespaces from inside;
  - a read-only `/usr` and nothing else of the host, so no `/home`, no `/etc`, no credentials,
    no ClickHouse;
  - an address-space rlimit.

  It reads the files on stdin and can write only its output directory. Each object gets 300
  seconds.

### How they are built

A second pass over `debian_binary_files` and `debian_binary_release_files`; nothing is fetched.
One file is listed for each distinct content. The list is cut into chunks of about 2 GB, and eight chunks are read at a time, each by its
own query into its own sandboxed parser. An object found in two places, such as a `.o` in two
libraries or a file that is also an archive member, is parsed once: the parallel parsers claim
objects through a shared directory.

The pass is resumable in the same way as the load:

- The list is **pinned** together with a fingerprint of the input and of the parser.
- Inserts are recorded by query id, and a failed one is undone part by part.
- The swap is refused unless:
  - the staged rows equal what the chunk markers say;
  - every listed file was read;
  - no object appears twice;
  - under 1% of objects have errors other than unreadable DWARF.

**Incremental.** An object's rows depend only on its bytes and the parser, so a run reads only the
objects that are not yet in `debian_binary_elf` and appends them. The parser is given the list of
those already there, so a new static library whose members other libraries already had adds only
its new members. The swap is also refused if any staged object is already in the table. The
releases' objects are read once rather than every week with sid. The price: an object that left
sid stays in the tables until the next full rebuild, which happens when `elf_meta.py` or
pyelftools change, or with `ELF_FORCE=1`, and keeps only what some file still has.

It runs at the end of the weekly update, and is skipped when neither the files nor the parser have
changed. `lib/run.sh debian_binary elf` runs it alone.

The monitor reads e_entry, e_phnum and e_shnum straight from the raw header bytes in
`debian_binary_files.head` for every 64-bit little-endian ELF file. It compares them with what the
parser recorded, and checks that every symbol table has as many rows as its section has entries.

## Scope

- **amd64 and all.** The other eight release architectures are about another 75 GB of `.deb`s
  each; `architecture` is in the key, so adding one is `DEB_ARCHES` and a reload, not a new schema.
- **Unstable**, for the same reason as the source dataset: it is the one suite that has everything.
  The stable releases are in tables of their own, see above.
- **All four components.** `component` keeps `main` (free by Debian's definition) apart from
  `contrib`, `non-free` and `non-free-firmware`.
- **`-dbgsym` packages are not in it.** They live in a separate archive, `debian-debug`, not in the
  `pool/` this reads. The few `-dbg` packages in the main archive are in it.

## How it is loaded

Each `.deb` is read in one forward pass straight out of the HTTP response: the `ar` container, then
each tarball through whichever of xz, zstd, gzip or bzip2 it was compressed with. Nothing is
unpacked to disk and no member is held in memory whole. The `.deb`'s SHA256 is checked against
the index as it streams, so a truncated download or a stale CDN object is retried rather than
stored short. Six parallel streams from `deb.debian.org`, the CDN in front of the mirror network.

The load runs in chunks of about 2 GB of `.deb`s into a staging table, and the whole table is
swapped in at the end. The index is **pinned** for as long as the staging table exists, so a run
that dies resumes against the same index and the same chunk boundaries. A chunk's marker is
written only after its rows have been counted in the staging table. A run that dies mid-insert
therefore leaves rows no marker accounts for, and the next run deletes them before doing that chunk
again.

Two independent witnesses guard the swap: every `.deb` the index lists must have loaded (a few
that dinstall removed from the pool during a long load are tolerated), and the package table's
totals must equal the files table's row count. The monitor also checks a hundred packages against
`md5sums`, the MD5 of every installed file that `dh_md5sums` wrote at build time — a record this
loader did not produce.

Weekly, `40 1 * * 4`, two days after the source dataset's run. sid changes every day, so in practice
each run is a full reload. The stable releases come after, the same way, release by release, each
with its own staging tables and pinned index. Each release goes live as soon as it is loaded. They
use four streams, not six, because archive.debian.org is one host and not a CDN.

## On reuse

These are other people's works, redistributed in full, exactly as Debian redistributes them. Every
package carries its license in `/usr/share/doc/<package>/copyright`, which is itself a row here:
`WHERE path = concat('/usr/share/doc/', package, '/copyright')`. `main` is DFSG-free; `contrib`,
`non-free` and `non-free-firmware` are not, and `component` is how to exclude them.

## Example queries

Queries 07 to 14 draw pictures: they end in `FORMAT PNG` (13 is an animated PNG), so redirect
the client's output to a file, as each one's first comment shows.

| | |
|---|---|
| `01_every_setuid_binary_in_debian.sql` | the privileged programs of a default install |
| `02_what_kind_of_elf_objects.sql` | ELF objects by class, type and machine, from 64-byte headers |
| `03_vendored_copies_of_zlib.sql` | binaries carrying their own zlib, by version |
| `04_the_same_bytes_in_many_packages.sql` | identical files shipped by the most packages |
| `05_maintainer_scripts_that_touch_the_network.sql` | install scripts that call wget or curl |
| `06_from_source_to_binary.sql` | source lines in, installed bytes out, joined to `debian` |
| `07_a_binary_byte_by_byte.sql` | `/usr/bin/ls` as an image, one pixel per byte, coloured by byte class |
| `08_the_same_binary_on_a_hilbert_curve.sql` | the same, along a Hilbert curve so each section is one region |
| `09_entropy_on_a_hilbert_curve.sql` | busybox coloured by the entropy of each 64-byte block |
| `10_trigrams_as_colours.sql` | each overlapping byte trigram painted as its own RGB colour |
| `11_trigrams_on_a_hilbert_curve.sql` | the trigram colours along a Hilbert curve |
| `12_digram_fingerprints.sql` | byte-pair dot plots of x86-64 and AArch64 libc, a JPEG and the GPL |
| `13_trigram_cloud.sql` | libc's trigrams as a rotating 3-D point cloud, an animated PNG |
| `14_instruction_sets_by_their_bytes.sql` | byte histograms of 512 programs for eight ISAs, one row each |
| `15_how_hardened_are_debians_programs.sql` | checksec for every program in `/usr/bin` and `/usr/sbin` |
| `16_the_newest_glibc_each_program_needs.sql` | the oldest glibc each binary runs on, from its symbol versions |
| `17_the_libraries_everything_links_against.sql` | the most-needed shared libraries, from DT_NEEDED |
| `18_the_biggest_functions_in_debian.sql` | the longest functions, by symbol size |
| `19_the_compilers_that_built_debian.sql` | compilers and linkers, from `.comment` |
| `20_who_still_calls_the_dangerous_functions.sql` | packages whose programs import gets, strcpy, system and friends |
| `21_go_toolchains_in_the_archive.sql` | the Go toolchains the Go programs were built with |
| `22_optimisation_levels_from_debug_info.sql` | `-O` levels and languages, from DWARF producers |
| `23_tracing_probes_compiled_into_binaries.sql` | USDT probes by provider, decoded from ELF notes |

Queries 24 to 30 are about the stable releases.

| | |
|---|---|
| `24_thirty_years_of_debian_in_numbers.sql` | packages, `.deb` bytes, installed size and files per release |
| `25_the_life_of_bin_ls.sql` | `ls` in every release: package, version, size, ELF header |
| `26_how_debs_were_compressed.sql` | 0.939000, gzip, bzip2, xz and zstd `.deb`s, release by release |
| `27_hardening_across_releases.sql` | checksec of every program, release by release |
| `28_files_that_never_changed.sql` | the same bytes at the same path in the most releases |
| `29_where_files_live_over_time.sql` | /usr/share, multiarch, X11R6 and the /usr merge, by share of files |
| `30_setuid_programs_by_release.sql` | the setuid-root programs of each release |
