# Debian binaries — every file of every package, bytes included

Every binary package of Debian unstable for amd64: **79,642 `.deb`s**, 166.7 GB as published and
about 740 GB installed. Every member of every `.deb` is a row — each file with its contents,
and each directory, symlink and device node with its metadata — so the
whole distribution can be queried as data: grep machine code, read ELF headers, find every
setuid program, hash-match a file against everything Debian ships, or read every maintainer
script that runs as root at install time.

It is the companion of [debian](../debian/), which is the **source** of the same suite, one row per
line. `source` and `source_version` here are the key of `debian_packages` there, so a binary
joins to the code it was built from.

## Tables

| Table | Rows | Description |
|---|---|---|
| `debian_binary_files` | 12,257,400 | one row per tar member of every `.deb`, with `content` |
| `debian_binary_packages` | 79,642 | one row per `.deb`, from the `Packages` index, with totals from the files |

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

## Scope

- **amd64 and all.** The other eight release architectures are about another 75 GB of `.deb`s
  each; `architecture` is in the key, so adding one is `DEB_ARCHES` and a reload, not a new schema.
- **Unstable**, for the same reason as the source dataset: it is the one suite that has everything.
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
each run is a full reload.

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
