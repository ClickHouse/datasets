# Bluesky firehose — every public post, like and follow of the network, as it happens

Every public event of the Bluesky social network (posts, likes, follows, reposts, blocks, profile updates,
identity and account events) captured live from the [Jetstream](https://github.com/bluesky-social/jetstream)
firehose and stored as raw JSON with the ClickHouse `JSON` type. Tens of millions of events per day.

- Source: `wss://jetstream{1,2}.us-{east,west}.bsky.network/subscribe`
- Updates: continuous (daemon); no history before the collector started
- Data is public under the AT Protocol; posts may be deleted later by their authors

## Tables

| Table | Rows | Description |
|---|---|---|
| `bluesky` | growing | `time` of ingestion, `data` the Jetstream event (`data.did`, `data.commit.collection`, `data.commit.record.text`, ...) |

## Example queries

See [`queries/`](queries/) for JSON path access, e.g. `data.commit.record.text.:String`.
