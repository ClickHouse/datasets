#!/usr/bin/env python3
"""Turns a clone of reddelexc/hackerone-reports into rows for hackerone_reports.

    parse.py <clone> > reports.jsonl

The rows are data.csv at HEAD. Every older version of the file is read too, for one thing: the date
of the first commit that lists each report. Stops at anything it does not know.
"""
import csv
import io
import json
import re
import subprocess
import sys
from decimal import Decimal

FIELDS = ["program", "title", "link", "upvotes", "bounty", "vuln_type"]
LINK = re.compile(r"hackerone\.com/reports/([0-9]+)")


def git(repo, *args):
    return subprocess.run(["git", "-C", repo, *args], check=True, stdout=subprocess.PIPE).stdout.decode("utf-8")


def report_id(link):
    m = LINK.fullmatch(link)
    if not m:
        sys.exit(f"unexpected link: {link!r}")
    return int(m[1])


def main(repo):
    first_seen = {}
    commits = git(repo, "log", "--reverse", "--format=%H %cs", "--", "data.csv").splitlines()
    for line in commits:
        commit, date = line.split()
        reader = csv.DictReader(io.StringIO(git(repo, "show", f"{commit}:data.csv"), newline=""))
        rows = list(reader)  # the last one is HEAD's
        for row in rows:
            i = report_id(row["link"])
            first_seen[i] = min(date, first_seen.get(i, date))

    if reader.fieldnames != FIELDS:
        sys.exit(f"the columns of data.csv changed: {reader.fieldnames}")
    done = set()
    for row in rows:
        i = report_id(row["link"])
        if None in row or None in row.values():
            sys.exit(f"report {i}: wrong number of fields")
        # A report the source has listed but not fetched yet has no title; the next version has it.
        # The first versions of the file also held some reports twice.
        if not row["title"].strip() or i in done:
            print(f"skipped {i}: no title or a duplicate", file=sys.stderr)
            continue
        done.add(i)
        print(json.dumps({
            "id": i,
            "first_seen": first_seen[i],
            "program": row["program"].strip(),
            "title": row["title"].strip(),
            "weakness": row["vuln_type"].strip(),
            "upvotes": int(row["upvotes"]),
            "bounty": str(Decimal(row["bounty"])),
        }, ensure_ascii=False))


if __name__ == "__main__":
    main(sys.argv[1])
