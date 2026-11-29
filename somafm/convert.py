#!/usr/bin/env python3
"""somafm-json -> JSONEachRow for somafm_plays and somafm_channels.

    convert.py plays    music.json > plays.jsonl
    convert.py channels meta.json  > channels.jsonl

music.json is {channel: {"1": play, "2": play, ...}}; meta.json is TinyDB's
{"_default": {"1": channel, ...}}. A key this script does not know stops it: ClickHouse would
fill a column it could not find with a default and say nothing.
"""
import json
import sys

PLAY_KEYS = {"played_at", "artist_name", "artist_link", "song_name", "album_name", "album_link"}
CHANNEL_KEYS = {"id", "title", "description", "dj", "djmail", "genre", "image", "largeimage",
                "xlimage", "twitter", "updated", "playlists", "preroll", "listeners",
                "lastPlaying", "featured"}


def die(msg):
    sys.exit(f"convert.py: {msg}")


def plays(doc):
    for channel, rows in doc.items():
        for key, p in rows.items():
            extra = set(p) - PLAY_KEYS
            if extra:
                die(f"{channel}/{key}: unknown keys {sorted(extra)}")
            at = p["played_at"]
            if not at.endswith(("-07:00", "-08:00")):
                die(f"{channel}/{key}: unexpected offset in {at!r}")
            yield {
                "channel": channel,
                # ISO 8601 with offset; parsed with date_time_input_format=best_effort.
                "played_at": at,
                "artist": p["artist_name"],
                "title": p["song_name"],
                "album": p["album_name"],
                "artist_link": p["artist_link"],
                "album_link": p.get("album_link", ""),
            }


def channels(doc):
    for key, c in doc["_default"].items():
        extra = set(c) - CHANNEL_KEYS
        if extra:
            die(f"channel {key}: unknown keys {sorted(extra)}")
        for pl in c["playlists"]:
            if set(pl) != {"url", "format", "quality"}:
                die(f"channel {c['id']}: unexpected playlist keys {sorted(pl)}")
        yield {
            "id": c["id"], "title": c["title"], "description": c["description"], "dj": c["dj"],
            "djmail": c["djmail"], "genre": c["genre"], "image": c["image"],
            "largeimage": c["largeimage"], "xlimage": c["xlimage"], "twitter": c["twitter"],
            "updated": int(c["updated"]),
            "playlists": c["playlists"],
            "preroll": c["preroll"], "listeners": int(c["listeners"]),
            "last_playing": c["lastPlaying"],
            "featured": int(c["featured"]) if "featured" in c else None,
        }


def main():
    kind, path = sys.argv[1], sys.argv[2]
    with open(path, encoding="utf-8") as f:
        doc = json.load(f)
    gen = {"plays": plays, "channels": channels}[kind]
    out = sys.stdout
    for row in gen(doc):
        out.write(json.dumps(row, ensure_ascii=False))
        out.write("\n")


if __name__ == "__main__":
    main()
