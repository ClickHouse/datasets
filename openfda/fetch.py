#!/usr/bin/env python3
"""Downloads openFDA's bulk files: fetch.py <manifest> <directory> <workers> <endpoint>...

One file per partition of the manifest, at <directory>/<endpoint>/<name>.zip. FDA rewrites the files in
place, so a file already there is kept only if it has the size and the ETag the server gives now.
Every file is checked against its own metadata: a zip that reads to the end is checked later, by the
CRC, when it is unpacked.

The server answers 429 with a Retry-After of ten minutes to a client that asks too quickly, so requests
start at least OPENFDA_REQUEST_INTERVAL seconds apart (default 6) over all workers, and a 429 stops all of
them for as long as the server asked and makes the interval half as long again. Prints nothing on success and exits non-zero if any file could not be had."""
import concurrent.futures, json, os, sys, threading, time, urllib.error, urllib.request

AGENT = {"User-Agent": "clickhouse-datasets"}

interval = float(os.environ.get("OPENFDA_REQUEST_INTERVAL", 6))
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
            interval *= 1.5
        next_request = max(next_request, time.monotonic() + seconds)

def fetch(url, path):
    error = None
    for attempt in range(8):
        if attempt:
            time.sleep(min(5 * 2 ** attempt, 60))
        wait_for_turn()
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=60) as r:
                etag, size = r.headers["ETag"], int(r.headers["Content-Length"])
                try:
                    if os.path.getsize(path) == size and open(path + ".etag").read() == etag:
                        return None
                except FileNotFoundError:
                    pass
                with open(path + ".part", "wb") as f:
                    while chunk := r.read(1 << 20):
                        f.write(chunk)
            if os.path.getsize(path + ".part") != size:
                raise IOError("short read")
            os.replace(path + ".part", path)
            with open(path + ".etag", "w") as f:
                f.write(etag)
            return None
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
            jobs.append((p["file"], f"{directory}/{endpoint}/{file}"))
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
