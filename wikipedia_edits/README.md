# Wikipedia recent changes — the live stream of every edit across all Wikimedia wikis

The live stream of all edits, page creations and log events across all Wikimedia wikis, from the
[EventStreams](https://wikitech.wikimedia.org/wiki/Event_Platform/EventStreams) `recentchange` feed,
stored as raw JSON. About one million events per day.

- Source: https://stream.wikimedia.org/v2/stream/recentchange (Server-Sent Events)
- Updates: continuous (daemon), resuming from Kafka offsets stored in the table; no history before the collector started
- License: edit metadata is CC0

## Tables

| Table | Rows | Description |
|---|---|---|
| `wikipedia_edits` | growing | `time` of ingestion, `data` the event (`data.wiki`, `data.title`, `data.user`, `data.bot`, `data.type`, `data.length.old/new`, ...) |

## Example queries

See [`queries/`](queries/).
