#!/usr/bin/env python3
"""Reads AEMO's MMS Data Model Report (HTML) into JSON: every table with its comment, primary key and columns.

    datamodel.py <directory of Elec*.htm> > datamodel.json

The report: https://nemweb.com.au/Reports/Current/MMSDataModelReport/Electricity/
"""
import glob, html, json, re, sys


def text(s):
    return re.sub(r'\s+', ' ', html.unescape(re.sub(r'<[^>]+>', ' ', s))).strip()


def grid(s):
    return [[text(c) for c in re.findall(r'<td[^>]*>(.*?)</td>', r, re.S)] for r in re.findall(r'<tr>(.*?)</tr>', s, re.S)]


def page(f):
    m = re.search(r'Elec(\d+)(?:_(\d+))?\.htm', f)
    return int(m.group(1)), int(m.group(2) or 0)


# The pages are read as one document: a long table is cut in the middle of its columns and goes on at
# the top of the next page (Elec20.htm, then Elec20_1.htm), under a second "Content" heading.
out, doc = {}, ''
for f in sorted(glob.glob(sys.argv[1] + '/Elec[0-9]*.htm'), key=page):
    t = open(f, encoding='utf8', errors='replace').read()
    t = re.sub(r'<table><tr>\s*<td><table class="NavGroup">.*?(?=<h[123]>|<table class="Grid"|</body>)', '', t, flags=re.S)
    doc += t
TYPE = re.compile(r'(DATE|TIMESTAMP|NUMBER|N?VARCHAR2?|CHAR|CLOB|BLOB|INTEGER|FLOAT)', re.I)
for part in re.split(r'(?=<h2>)', doc):
    m = re.match(r'<h2>\s*<a name="\d+">Table: ([A-Z0-9_]+)', part)
    if not m: continue
    name, sec = m.group(1), {}
    for s in re.split(r'(?=<h3>)', part)[1:]:
        k = text(re.match(r'<h3>(.*?)</h3>', s, re.S).group(1))
        sec[k] = sec.get(k, '') + s  # the next page repeats the "Content" heading
    comment = next((r[1] for r in grid(sec.get(name, '')) if len(r) > 1 and r[0] == 'Comment'), '')
    pk = [r[0] for r in grid(sec.get('Primary Key Columns', '')) if len(r) == 1 and re.fullmatch(r'[A-Z0-9_]+', r[0])]
    vis = next((r[2] for r in grid(sec.get('Notes', '')) if len(r) > 2 and r[0] == 'Visibility'), '')
    cols = [dict(name=r[0].upper(), type=r[1].upper(), mandatory=r[2] == 'X', comment=r[3] if len(r) > 3 else '')
            for r in grid(sec.get('Content', '')) if len(r) >= 3 and TYPE.match(r[1])]
    out[name] = dict(comment=comment, visibility=vis, pk=pk, columns=cols)
json.dump(out, sys.stdout, indent=0)
