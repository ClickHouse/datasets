#!/usr/bin/env python3
"""What is left to load, smallest unit first.

A unit is one month of one measurement. The exception is the month that is still being written: it
gains a day every night, and re-reading a 60 GB month of .se to pick up one of them is exactly the
undue load OpenINTEL's terms ask us not to cause, so the current month is loaded a day at a time.
When the month is complete it is read once more as a whole - which drops the partition and replaces
those days - so a day that failed halfway cannot leave anything behind for longer than a month.
"""
import argparse, collections, datetime, re, sys

TOPLIST = {"alexa", "crux", "majestic", "radar", "tranco", "umbrella"}

def field(key, name):
    m = re.search(rf"(?:^|/){name}=([^/]+)", key)
    return m.group(1) if m else ""

def main():
    ap = argparse.ArgumentParser()
    for a in ("loaded", "fdns", "rir", "ptl", "cctld"):
        ap.add_argument(f"--{a}", required=True)
    ap.add_argument("--recent", action="store_true",
                    help="only this month and last, for the daily update")
    args = ap.parse_args()

    loaded = {l.strip() for l in open(args.loaded) if l.strip()}
    now = datetime.datetime.now(datetime.timezone.utc)
    current = (f"{now.year:04d}", f"{now.month:02d}")
    prev = (now.replace(day=1) - datetime.timedelta(days=1))
    recent_keys = {current, (f"{prev.year:04d}", f"{prev.month:02d}")}

    units = []          # (bytes, kind, a, b, c)
    def add(size, kind, a, b, c, unit):
        if unit in loaded:
            return
        if args.recent and (b, c) not in recent_keys and kind != "ptl":
            return
        units.append((size, kind, a, b, c))

    # Forward DNS: months, and days for the month still in progress.
    months, days = collections.Counter(), collections.Counter()
    for line in open(args.fdns):
        key, size = line.rstrip("\n").split("\t")
        src, y, m, d = field(key, "source"), field(key, "year"), field(key, "month"), field(key, "day")
        if not (src and y and m and d):
            continue
        months[(src, y, m)] += int(size)
        days[(src, y, m, d)] += int(size)
    for (src, y, m), size in months.items():
        basis = "toplist" if src in TOPLIST else "zonefile"
        base = f"openintel-public/fdns/basis={basis}/source={src}/year={y}/month={m}"
        if base in loaded:
            continue
        # A month already part-loaded a day at a time is finished the same way. There is no
        # partition to wipe any more, so nothing may be read twice: either the month is loaded whole
        # or it is loaded in days, and a month that has some days already keeps going in days.
        by_day = (y, m) == current or any(f"{base}/day={d}" in loaded for (s2, y2, m2, d) in days
                                          if (s2, y2, m2) == (src, y, m))
        if by_day:
            for (s2, y2, m2, d), dsize in days.items():
                if (s2, y2, m2) == (src, y, m):
                    add(dsize, "fdns_day", src, f"{y}-{m}", d, f"{base}/day={d}")
        else:
            add(size, "fdns", src, y, m, base)

    # RIR-level reverse DNS and WHOIS: months.
    rir = collections.Counter()
    for line in open(args.rir):
        key, size = line.rstrip("\n").split("\t")
        kind = "rdns" if key.startswith("rirs-rdns-formatted") else "whois"
        y, m = field(key, "year"), field(key, "month")
        if y and m:
            rir[(kind, y, m)] += int(size)
    for (kind, y, m), size in rir.items():
        d = "rirs-rdns-formatted" if kind == "rdns" else "whois-formatted"
        add(size, "rir", kind, y, m, f"rir-data/{d}/type=enriched/year={y}/month={m}")

    # Prefix and AS top lists: weeks.
    ptl = collections.Counter()
    for line in open(args.ptl):
        key, size = line.rstrip("\n").split("\t")
        parts = key.split("/")
        if len(parts) < 2:
            continue
        kind = "prefix" if parts[0] == "prefix-top-lists" else "as"
        ptl[(kind, parts[1])] += int(size)
    for (kind, week), size in ptl.items():
        d = "prefix-top-lists" if kind == "prefix" else "as-top-lists"
        add(size, "ptl", kind, week, "-", f"openintel-ptl/{d}/{week}")

    # ccTLD name lists: TLD-months.
    cc = collections.Counter()
    for line in open(args.cctld):
        key, size = line.rstrip("\n").split("\t")
        t, y, m = field(key, "tld"), field(key, "year"), field(key, "month")
        if t and y and m:
            cc[(t, y, m)] += int(size)
    for (t, y, m), size in cc.items():
        add(size, "cctld", t, y, m, f"seeseetld/lists/tld={t}/year={y}/month={m}")

    for size, kind, a, b, c in sorted(units):
        print(f"{kind}\t{a}\t{b}\t{c}")

if __name__ == "__main__":
    main()
