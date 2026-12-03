# GitHub files — 10.9 billion files from repository archives, binary included

The contents of GitHub repository archives, one row per file: path, size, SHA1, whether it is valid
UTF-8, and the bytes themselves. 472 TiB of file content: 9.03 billion text files (149 TiB) and
1.89 billion binary ones (323 TiB) — images, archives, fonts, compiled objects, data.

- Source: a ClickHouse Cloud service (`AI_CH_*` in `config.env`), table `default.github_files`;
  copied unit by unit and checked against it by count and content hash
- Coverage: 10,912,921,624 files
- Updates: none; a fixed snapshot, with no upstream to reload it from
- License: each file keeps the licence of its repository, which this table does not record

## Tables

| Table | Rows | Description |
|---|---|---|
| `github_files` | 10.9 B | one file: path, size, content, SHA1, is_valid_utf8 |

## Notes

- **`path` is `/<owner>@<repository>.zip::<repository>-<branch>/<path in the repository>`** and the
  sort key, so a repository is a prefix and one range: `WHERE startsWith(path, '/owner@repo.zip::')`.
- **The full-text index covers files of at most 1 MiB that are valid UTF-8**, and `hasToken` does
  not see the others. Binary content split on non-alphanumerics is noise, and so are megabyte-sized
  minified bundles and data dumps. Search those with `position()` or `LIKE`, narrowed by path first.
- **Content is the biggest column in the collection.** A query that reads `content` without a path
  condition reads hundreds of terabytes; `path`, `size` and `is_valid_utf8` alone are cheap.

## Example queries

See [`queries/`](queries/).
