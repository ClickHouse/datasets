#!/usr/bin/env python3
"""Downloads openFDA's bulk files: fetch.py <manifest> <directory> <workers> <endpoint>...

One file per partition of the manifest, at <directory>/<endpoint>/<name>.zip, and next to it <name>.zip.etag with
the date of the export, from inside the file, and the ETag. FDA rewrites all files every morning, mostly with the
same content, and every few days gives them a new export date, also with the same content: 15 of 15 files of the
exports of 2026-12-18 and 2026-12-25 differed in nothing but the date. So a file is good if it is of the export of
the manifest, or if it has the number of records and the size that the manifest says. A download that is interrupted
goes on where it stopped. If FDA publishes other data meanwhile, this fails, and the next run, with a new manifest,
keeps the files that did not change.

The server answers 429 with a Retry-After of ten minutes to a client that asks too quickly, and does not say
what is too quickly. It was about 60 files an hour in December 2026. So requests start at least some seconds apart over all workers, and a 429 stops all of them
for as long as the server asked and makes the interval half as long again. <directory>/interval keeps it for the
next run. Prints nothing on success and exits non-zero if any file could not be had."""
import concurrent.futures, json, os, re, sys, threading, time, urllib.error, urllib.request, zipfile

AGENT = {"User-Agent": "clickhouse-datasets"}

interval_file = sys.argv[2] + "/interval"
try:
    interval = float(open(interval_file).read())
except (FileNotFoundError, ValueError):
    interval = 60.0
# The first request waits too, or a loop that runs this once per endpoint would have no pace at all.
lock, next_request = threading.Lock(), time.monotonic() + interval

def wait_for_turn():
    global next_request
    while True:
        with lock:
            now = time.monotonic()
            if now >= next_request:
                next_request = now + interval
                return
            delay = next_request - now
        time.sleep(delay)

def hold_all(seconds):
    global next_request, interval
    with lock:
        if time.monotonic() + seconds - next_request > 60:  # once, not for every worker that is refused
            interval = min(interval * 1.5, 120)
            with open(interval_file, "w") as f:
                f.write(str(interval))
        next_request = max(next_request, time.monotonic() + seconds)

def header(path):
    """The date of the export and the number of records, which the file has before the records themselves."""
    with zipfile.ZipFile(path) as z, z.open(z.namelist()[0]) as f:
        head = f.read(4096)
    return re.search(rb'"last_updated": "([0-9-]{10})"', head)[1].decode(), int(re.search(rb'"limit": ([0-9]+)', head)[1])

def is_good(path, partition, wanted):
    date, records = header(path)
    # size_mb is the size of the zip rounded to 0.01, and another date changes the size by a few bytes.
    size = abs(os.path.getsize(path) / 2 ** 20 - float(partition["size_mb"])) < 0.006
    return date == wanted or (records == int(partition["records"]) and size)

def fetch(partition, path, wanted):
    url = partition["file"]
    if os.path.exists(path) and os.path.exists(path + ".etag") and is_good(path, partition, wanted):
        return None
    error = None
    for attempt in range(8):
        if attempt:
            time.sleep(min(5 * 2 ** attempt, 60))
        wait_for_turn()
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=60) as r:
                etag, size = r.headers["ETag"], int(r.headers["Content-Length"])
                with open(path + ".part", "wb") as f:
                    while chunk := r.read(1 << 20):
                        f.write(chunk)
            if os.path.getsize(path + ".part") != size:
                raise IOError("short read")
            date = header(path + ".part")[0]
            os.replace(path + ".part", path)
            with open(path + ".etag", "w") as f:
                f.write(f"{date} {etag}")
            return None if is_good(path, partition, wanted) else f"{url}: is of the export of {date}, the manifest of {wanted}"
        except urllib.error.HTTPError as e:
            error = f"{url}: {e!r}"
            if e.code == 429:
                seconds = int(e.headers.get("Retry-After") or 600) + 30
                print(f"{time.strftime('%T')} rate limited, waiting {seconds} s", file=sys.stderr, flush=True)
                hold_all(seconds)
            elif e.code in (403, 404):
                return error
        except Exception as e:
            error = f"{url}: {e!r}"
    return error

def main():
    manifest, directory, workers, endpoints = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4:]
    results, jobs = json.load(open(manifest))["results"], []
    for endpoint in endpoints:
        group, name = endpoint.split("/")
        base = f"https://download.open.fda.gov/{endpoint}/"
        os.makedirs(f"{directory}/{endpoint}", exist_ok=True)
        wanted = set()
        for p in results[group][name]["partitions"]:
            if not p["file"].startswith(base):
                sys.exit(f"unexpected URL in the manifest: {p['file']}")
            file = p["file"][len(base):].replace("/", "-")
            wanted.add(file)
            jobs.append((p, f"{directory}/{endpoint}/{file}", results[group][name]["export_date"]))
        # A quarter that is split differently from last time leaves files that would be loaded twice.
        for file in os.listdir(f"{directory}/{endpoint}"):
            if file.removesuffix(".etag") not in wanted:
                os.remove(f"{directory}/{endpoint}/{file}")
    with concurrent.futures.ThreadPoolExecutor(workers) as pool:
        errors = [e for e in pool.map(lambda j: fetch(*j), jobs) if e]
    for e in errors:
        print(e, file=sys.stderr)
    sys.exit(1 if errors else 0)

main()
