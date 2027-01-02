#!/usr/bin/env python3
"""Streams a Stack Exchange data dump XML file (<rows><row .../>...</rows>) to JSONEachRow on stdout."""
import sys, json
import xml.etree.ElementTree as ET

out = sys.stdout
for event, elem in ET.iterparse(sys.stdin.buffer, events=("end",)):
    if elem.tag == "row":
        row = elem.attrib
        # Badges say TagBased="True"/"False". As a JSON string ClickHouse refuses it for a Bool
        # column, which failed every update at Badges, after posts, votes, comments and users.
        if "TagBased" in row:
            row["TagBased"] = row["TagBased"].lower() == "true"
        out.write(json.dumps(row, ensure_ascii=False))
        out.write("\n")
        elem.clear()
