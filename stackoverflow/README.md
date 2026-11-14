# Stack Overflow — every post, user, vote, comment and badge from the data dump

Every post, user, vote, comment, badge, post link and post history entry of Stack Overflow from the
[Stack Exchange data dump](https://archive.org/details/stackexchange) (CC BY-SA 4.0). Small in rows for
ClickHouse (60 M posts) but heavy in text: 38 GB of post bodies and 67 GB of post history.

- Source: https://archive.org/download/stackexchange (quarterly XML dumps); initial load from the
  Parquet snapshot at https://datasets-documentation.s3.eu-west-3.amazonaws.com/stackoverflow/parquet/
- Raw dumps mirrored at `raw/stackoverflow/<dump date>/`
- Updates: monthly check for a new dump; full rebuild when one appears. **None has appeared
  since 2024-04-07** - Stack Exchange stopped publishing to archive.org after that, so the
  posts here end on 2024-03-31 and that is the whole of what was ever released
- Schema documentation: https://meta.stackexchange.com/questions/2677

## Tables

| Table | Rows | Description |
|---|---|---|
| `stackoverflow_posts` | 60 M | Questions, answers, wikis with bodies, tags, scores |
| `stackoverflow_votes` | 239 M | Votes by type |
| `stackoverflow_comments` | 90 M | Comments |
| `stackoverflow_users` | 22 M | Users with reputation |
| `stackoverflow_badges` | 51 M | Badges awarded |
| `stackoverflow_postlinks` | 6.5 M | Links and duplicates between posts |
| `stackoverflow_posthistory` | 161 M | Every edit of every post |

## Example queries

See [`queries/`](queries/).
