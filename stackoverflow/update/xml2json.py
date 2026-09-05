#!/usr/bin/env python3
"""Streams a Stack Exchange data dump XML file (<rows><row .../>...</rows>) to JSONEachRow on stdout."""
import sys, json
import xml.etree.ElementTree as ET

out = sys.stdout
for event, elem in ET.iterparse(sys.stdin.buffer, events=("end",)):
    if elem.tag == "row":
        out.write(json.dumps(elem.attrib, ensure_ascii=False))
        out.write("\n")
        elem.clear()
