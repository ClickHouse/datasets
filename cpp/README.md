# C and C++ on GitHub — 1.68 billion source files of 2.64 million repositories

Every C and C++ file (`.h`, `.c`, `.cpp`, `.hpp`, `.cc`, `.cxx`, `.hxx`, `.c++`, `.h++`) of the
default branch of 2.64 million GitHub repositories, with its full text, line counts and SHA1.

- Source: a ClickHouse Cloud service (`AI_CH_*` in `config.env`), table `default.cpp`, built there
  from repository archives; copied unit by unit and checked against it by count and content hash
- Coverage: 1,676,976,211 files, 21.9 TiB of source code
- Updates: none; a fixed snapshot, with no upstream to reload it from
- License: each file keeps the license of its repository, which this table does not record

## Tables

| Table | Rows | Description |
|---|---|---|
| `cpp` | 1.68 B | one file: owner, repository, branch, path, name, extension, size, lines, SHA1, content |

## Notes

- **Sorted by `(org, repo, file_path, file_name)`**: a repository is one range.
- **Vendored code repeats.** The same file — `sqlite3.c`, `stb_image.h`, `json.hpp` — is in thousands
  of repositories; `sha1` identifies identical content.
- **The full-text index covers files of at most 1 MiB that are valid UTF-8**, and `hasToken` does
  not see the others: search those with `position()` and `size > 1048576`.

## Example queries

See [`queries/`](queries/).
