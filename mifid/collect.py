#!/usr/bin/env python3
"""Downloads the delayed post-trade files that are not loaded yet.

    collect.py <done.tsv> <spool directory>

<done.tsv> holds "feed<TAB>YYYYMMDDHHMM" for every file already in the table or known to be empty.
Files go to <spool>/<feed>/<YYYYMMDDHHMM>.<json.gz|csv|csv.gz>. A file appears under its final name
only when it is complete. A file that is already in the spool is not downloaded again.

Exit code 1 if a source could not be listed, or if most of its downloads failed: the other sources
have still been collected, and what is missing is tried again by the next run.
"""
import concurrent.futures, json, os, re, shutil, sys, threading, time, urllib.error, urllib.request, zipfile, zlib
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

UA = {"User-Agent": "Mozilla/5.0 (compatible; datasets-collector/1.0)"}  # Nasdaq never answers curl's or Python's own
DBAG = ["DETR", "DFRA", "DXSC", "DGAT", "DEUR", "DEEX", "DPOW"]
CBOE = ["CEUX", "CAPA", "BATE", "CHIX", "BOTC"]
NASDAQ = ["EQUITY", "ETP", "FIXED_INCOME", "DERIVATIVES", "APA", "BALTIC_EQUITY", "BALTIC_FIXED_INCOME", "SPOTLIGHT"]
# The daily file of the derivatives lacks a quarter of the trades that are in the files per minute, and
# there is none for the APA and Spotlight.
NASDAQ_DAILY = {"EQUITY", "ETP", "FIXED_INCOME", "BALTIC_EQUITY", "BALTIC_FIXED_INCOME"}
CBOE_PAGE = "https://www.cboe.com/markets/eu/equities/transparency-data"
CBOE_BASE = "https://cdn.cboe.com/data/europe/equities/delayed_data"
GETTEX_PAGE = "https://www.gettex.de/en/trading/delayed-data/posttrade-data/"

done_path, spool = sys.argv[1], sys.argv[2]
done = set()
with open(done_path) as f:
    for line in f:
        parts = line.split()
        if len(parts) == 2:
            done.add((parts[0], parts[1]))
problems = []


nasdaq_lock, nasdaq_next = threading.Lock(), [0.0]


def pace(url, refused=False):
    """Nasdaq refuses with a 403 after about eight requests a minute, for a minute or so. An hour has
    180 new files and 8 listings, for which one request in 15 seconds is enough."""
    if "nasdaq.com" not in url:
        return
    with nasdaq_lock:
        now = time.monotonic()
        if refused:
            nasdaq_next[0] = now + 60
            return
        at = max(now, nasdaq_next[0])
        nasdaq_next[0] = at + 15
    time.sleep(at - now)


def get(url, timeout=60):
    pace(url)
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout) as r:
        return r.read()


def get_retry(url):
    for attempt in range(3):
        try:
            return get(url)
        except urllib.error.HTTPError as e:
            e.close()
            if e.code == 403 and "nasdaq.com" in url:
                pace(url, refused=True)
            elif e.code < 500:
                raise
            error = e
        except OSError as e:
            error = e
        time.sleep(2 * (attempt + 1))
    raise error


def list_dbag(series):
    # A file per minute and, once the day is over, one with the whole day in it. The daily file is
    # the minute files put together, so it is the only one downloaded: 7 requests a day, not 10,000.
    listing = json.loads(get_retry(f"https://mfs.deutsche-boerse.com/api/{series}-posttrade"))
    if not listing["CurrentFiles"]:
        raise ValueError("the listing is empty")
    for name in listing["CurrentFiles"]:
        m = re.fullmatch(rf"{series}-posttrade-daily-(\d{{4}})-(\d\d)-(\d\d)\.json\.gz", name)
        if m:
            yield series, "".join(m.groups()) + "0000", "json.gz", f"https://mfs.deutsche-boerse.com/api/download/{name}"


def list_nasdaq():
    api = "https://tradereports.nasdaq.com/api/regulatory"
    for asset_class in NASDAQ:
        query = f"type=POST_TRADE&assetClass={asset_class}"
        reports = json.loads(get_retry(f"{api}/trade-reports?{query}"))["reports"]
        if not reports:
            raise ValueError(f"the listing of {asset_class} is empty")
        for name in reports:
            stamp = name.rsplit("-posttrade-", 1)[1]
            url = f"{api}/trade-report/download?{query}&fileName={name}"
            daily = "T" not in stamp
            # Where the file of the whole day is complete, it is the only one downloaded.
            if daily != (asset_class in NASDAQ_DAILY):
                continue
            if daily:
                yield f"NASDAQ_{asset_class}", stamp.replace("-", "") + "0000", "csv.zip", url
                continue
            # The time in the name is Stockholm's; the times inside the file are UTC.
            local = datetime.strptime(stamp, "%Y-%m-%dT%H%M").replace(tzinfo=ZoneInfo("Europe/Stockholm"))
            yield f"NASDAQ_{asset_class}", local.astimezone(timezone.utc).strftime("%Y%m%d%H%M"), "csv", url


def list_cboe():
    # The path has a component that changes, so it is read off the page. The page lists one venue's
    # pre-trade files; the trade files of every venue sit beside them under the same component.
    page = get_retry(CBOE_PAGE).decode("utf-8", "replace")
    found = sorted(set(re.findall(r"delayed_data/\w+/([0-9a-f]+)/minute/\w+_(\d{8})_\d{4}\.csv", page)))
    now = datetime.now(timezone.utc)
    if not found:
        # Between midnight and the opening, and at the weekend, the page is empty.
        if now.weekday() >= 5 or now.hour < 9:
            return
        raise ValueError("no minute files on the page")
    # Minutes without trades have no file and answer 403, and nothing lists the ones that exist. So
    # every minute of the session is asked for once; the answer is remembered as "empty" only when
    # the minute is old enough that its file would have been there.
    for key, day in found:
        t = datetime.strptime(day, "%Y%m%d").replace(tzinfo=timezone.utc) + timedelta(hours=6)
        while t < min(now - timedelta(minutes=20), t.replace(hour=20, minute=0)):
            stamp = t.strftime("%Y%m%d%H%M")
            for venue in CBOE:
                yield (f"CBOE_{venue}", stamp, "csv",
                       f"{CBOE_BASE}/eqt_trade_{venue}/{key}/minute/eqt_trade_{venue}_{day}_{stamp[8:]}.csv")
            t += timedelta(minutes=1)


def list_gettex():
    page = get_retry(GETTEX_PAGE).decode("utf-8", "replace")
    urls = sorted(set(re.findall(r'https://[^"\s]+/posttrade\.\d{8}\.\d\d\.\d\d\.\w+\.csv\.gz', page)))
    if not urls:
        raise ValueError("no files on the page")
    for url in urls:
        day, hour, minute, segment = re.search(r"posttrade\.(\d{8})\.(\d\d)\.(\d\d)\.(\w+)\.csv", url).groups()
        yield f"GETTEX_{segment.upper()}", day + hour + minute, "csv.gz", url


def save(url, path, gzipped):
    """Streams url into path. A day of Frankfurt certificates is 600 MB packed and many gigabytes not."""
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r, open(path, "wb") as f:
        expected, size = r.headers.get("Content-Length"), 0
        unpack, ended = zlib.decompressobj(31), False
        while chunk := r.read(1 << 20):
            f.write(chunk)
            size += len(chunk)
            while gzipped and chunk:  # a truncated file must not be taken for a complete one
                unpack.decompress(chunk)
                ended = unpack.eof
                chunk = unpack.unused_data
                if ended:
                    unpack = zlib.decompressobj(31)
    if expected and int(expected) != size:
        raise OSError(f"{size} bytes of {expected}")
    if gzipped and not ended:
        raise OSError("the gzip stream is cut off")


def download(item):
    feed, stamp, ext, url = item
    path = f"{spool}/{feed}/{stamp}.{ext}"
    tmp = f"{path}.{threading.get_ident()}.tmp"
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for attempt in range(3):
        pace(url)
        try:
            save(url, tmp, ext.endswith("gz"))
            if ext == "csv.zip":
                with zipfile.ZipFile(tmp) as z, open(tmp + ".csv.tmp", "wb") as f:
                    shutil.copyfileobj(z.open(z.namelist()[0]), f)
                os.remove(tmp)
                os.rename(tmp + ".csv.tmp", path.removesuffix(".zip"))
            else:
                os.rename(tmp, path)
            return feed, None
        except urllib.error.HTTPError as e:
            e.close()
            error = e
            if e.code == 403 and feed.startswith("CBOE_"):
                open(path, "w").close()  # no trades in that minute
                return feed, None
            if e.code == 403 and feed.startswith("NASDAQ_"):
                pace(url, refused=True)
            elif e.code < 500 and e.code != 429:
                break
        except (OSError, EOFError, zlib.error, zipfile.BadZipFile) as e:
            error = e
        time.sleep(5 * (attempt + 1))
    if os.path.exists(tmp):
        os.remove(tmp)
    return feed, f"{url}: {error}"


def collect(name, listing, workers, pause=0, limit=None):
    try:
        items = [i for i in listing() if (i[0], i[1]) not in done
                 and not os.path.exists(f"{spool}/{i[0]}/{i[1]}.{i[2].removesuffix('.zip')}")]
    except Exception as e:
        problems.append(f"{name}: could not be listed: {e}")
        return
    # The oldest first, as they are the next to disappear. What is over the limit is left to later runs.
    items = sorted(items, key=lambda i: i[1])[:limit]
    failed = []
    blocked = threading.Event()
    streak = [0]

    def work(item):
        # A source that refuses everything is left alone until the next run.
        if blocked.is_set():
            return
        feed, error = download(item)
        time.sleep(pause)
        if error:
            failed.append(error)
            streak[0] += 1
            if streak[0] >= 20:
                blocked.set()
        else:
            streak[0] = 0

    with concurrent.futures.ThreadPoolExecutor(workers) as pool:
        list(pool.map(work, items))
    print(f"{name}: {len(items)} new files, {len(failed)} failed" + (", stopped early" if blocked.is_set() else ""),
          file=sys.stderr)
    if failed:
        print(f"{name}: first failure: {failed[0]}", file=sys.stderr)
    if blocked.is_set() or len(failed) * 2 > len(items):
        problems.append(f"{name}: {len(failed)} of {len(items)} downloads failed")


only = set(filter(None, os.environ.get("MIFID_ONLY", "").split(",")))  # names of sources: DETR,CBOE,...
sources = [(s, lambda s=s: list_dbag(s), 1) for s in DBAG]
# gettex answers 429 to parallel downloads
sources += [("NASDAQ", list_nasdaq, 1, 0, 200), ("CBOE", list_cboe, 6), ("GETTEX", list_gettex, 1, 0.5)]
with concurrent.futures.ThreadPoolExecutor(len(sources)) as pool:
    list(pool.map(lambda s: collect(*s), [s for s in sources if not only or s[0] in only]))
for p in problems:
    print("PROBLEM " + p, file=sys.stderr)
sys.exit(1 if problems else 0)
