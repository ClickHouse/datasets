#!/usr/bin/env bash
# Sets refresh_parts_interval on every table definition from its dataset's update cadence.
#
#   lib/refresh-intervals.sh           rewrite the <dataset>/*.sql files
#   lib/refresh-intervals.sh --check   report what would change and exit non-zero if anything would
#
# A refresh is a listing against the bucket, made by every reader that has the table attached, so the
# interval should follow how often the data actually changes: a daemon gets a minute, and a cron
# dataset gets roughly a quarter of its period rounded to a familiar unit — enough that a reader is
# never far behind, without polling a weekly dataset ten thousand times between two updates.
#
# A static dataset still gets one, every twelve hours. Its rows never change, but its PARTS do: the
# writer goes on merging them in the background, and the next publish rewrites the bucket to the
# merged layout and drops what came before. A reader that never re-lists keeps the part set it first
# saw, and the first read after such a publish fails - every part it knows about is gone, which it
# reports as broken parts rather than as a stale list, and the table then cannot load at all:
#     Suspiciously big size (9 parts, 5.50 GiB in total) of all broken parts to remove
# hls_crops did exactly that, on an ordinary merge of 9 parts into 1, and stayed unreadable until the
# reader was restarted. Twelve hours is one listing per reader per table per half-day, against a
# table that otherwise has no way back.
#
# Run it after changing a "# schedule:" header; --check belongs in review.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config

check=0
[ "${1:-}" != "--check" ] || check=1

python3 - "$REPO_ROOT" "$check" <<'PY'
import datetime, os, re, statistics, sys

repo, check = sys.argv[1], sys.argv[2] == "1"

def field(spec, lo, hi):
    """Expand one cron field into the set of values it matches."""
    out = set()
    for part in spec.split(","):
        step = 1
        if "/" in part:
            part, s = part.split("/", 1)
            step = int(s)
        if part in ("*", ""):
            start, end = lo, hi
        elif "-" in part:
            a, b = part.split("-", 1)
            start, end = int(a), int(b)
        else:
            start = end = int(part)
            if step > 1:
                end = hi
        out.update(range(start, end + 1, step))
    return out

def cron_period_seconds(expr):
    """Typical gap between firings, from two years of the schedule."""
    minute, hour, dom, month, dow = expr.split()
    minutes, hours = field(minute, 0, 59), field(hour, 0, 23)
    doms, months, dows = field(dom, 1, 31), field(month, 1, 12), field(dow, 0, 7)
    dom_restricted, dow_restricted = dom.strip() != "*", dow.strip() != "*"
    fires, day = [], datetime.date(2025, 1, 1)
    while day < datetime.date(2027, 1, 1):
        if day.month in months:
            d_ok = day.day in doms
            w_ok = ((day.weekday() + 1) % 7) in dows or (day.weekday() + 1) in dows
            # Standard cron: when both day-of-month and day-of-week are restricted, either matches.
            ok = (d_ok or w_ok) if (dom_restricted and dow_restricted) else (d_ok and w_ok)
            if ok:
                for h in sorted(hours):
                    for m in sorted(minutes):
                        fires.append(datetime.datetime.combine(day, datetime.time(h, m)))
        day += datetime.timedelta(days=1)
    if len(fires) < 2:
        return None
    gaps = [(b - a).total_seconds() for a, b in zip(fires, fires[1:])]
    return statistics.median(gaps)

# Roughly a quarter of the update period, rounded to something a person recognises.
BANDS = [(900, 60), (3600, 300), (6 * 3600, 1800), (86400, 3600), (7 * 86400, 21600)]
def interval_for(period):
    for limit, value in BANDS:
        if period <= limit:
            return value
    return 86400

# What a dataset gets when nothing about it changes on a schedule: still a refresh, slow, so that a
# merge followed by a publish is a few hours of staleness instead of an unreadable table.
STATIC = 12 * 3600

# The website's own metadata is not a dataset on a schedule. `lib/run.sh site populate` rewrites
# site_datasets, site_tables and site_queries whenever a README, an example query or a tag is
# edited, and until a reader re-lists, the edit is simply not on the site - twelve hours of that
# is no use for content. Three small tables, so a listing every five minutes costs nothing.
OWN_METADATA = {"site": 300}

def wanted(dataset):
    if dataset in OWN_METADATA:
        return OWN_METADATA[dataset]
    update = os.path.join(repo, dataset, "update", "run.sh")
    if not os.path.exists(update):
        return STATIC
    text = open(update).read()
    mode = (re.search(r"^# *mode: *(\S+)", text, re.M) or [None, ""])[1]
    if mode == "daemon":
        return 60
    schedule = re.search(r"^# *schedule: *(.+?)\s*$", text, re.M)
    if mode != "cron" or not schedule:
        return STATIC
    period = cron_period_seconds(schedule.group(1))
    return interval_for(period) if period else STATIC

SETTINGS = re.compile(r"^(SETTINGS disk = 'datasets'[^;\n]*?)(, refresh_parts_interval = \d+)?;$", re.M)
changed = []
for dataset in sorted(os.listdir(repo)):
    files = sorted(f for f in os.listdir(os.path.join(repo, dataset))
                   if f.endswith(".sql")) if os.path.isdir(os.path.join(repo, dataset)) else []
    if not files:
        continue
    target = wanted(dataset)
    suffix = "" if target is None else f", refresh_parts_interval = {target}"
    for name in files:
        path = os.path.join(repo, dataset, name)
        text = open(path).read()
        new = SETTINGS.sub(lambda m: m.group(1) + suffix + ";", text)
        if new != text:
            changed.append((f"{dataset}/{name}", target))
            if not check:
                open(path, "w").write(new)

for path, target in changed:
    print(f"{'would set' if check else 'set'} {path}: {'no refresh' if target is None else str(target) + 's'}")
print(f"{len(changed)} table definitions {'would change' if check else 'changed'}")
sys.exit(1 if (check and changed) else 0)
PY
