#!/usr/bin/env python3
"""Harvest the FCC public inspection file's station directory.

    harvest.py <out.jsonl> <summary.json>

The FCC's public inspection file system (publicfiles.fcc.gov) lists every TV, FM and AM station
that keeps an online public file, and has one record per station with its current license status,
channel, community, licensee and - for TV - network affiliation and Nielsen market. There is no
bulk export: the directory is three `getall` lists and then one request per facility, about
nineteen thousand in all.

What is written is a projection, not the response. Each facility record also carries the
station's contacts: the main studio's street address and phone, the person handling the public
file or cable carriage elections, with their name, title, e-mail address and phone. None of that
is written to disk here, not even temporarily; see README.md for what is kept and why. The
licensee's name is written as published and filtered in SQL (lib.sh), where the monitor can check
the same rule.

Politeness: FCC_PF_WORKERS workers (default 2), each waiting FCC_PF_INTERVAL seconds (default
0.5) between its requests, so about four requests a second at most. 429 and 5xx are retried with
a growing pause. A run of refusals (403) means the host has started blocking this client, and
the harvest stops rather than writing a partial directory - a partial one would replace a
complete one.

FCC_PF_LIMIT=<n> takes only the first n facilities of each list: for smoke tests only.
"""
import concurrent.futures, json, os, sys, threading, time, urllib.error, urllib.request

BASE = os.environ.get('FCC_PF_URL', 'https://publicfiles.fcc.gov/api/service')
UA = 'ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)'
WORKERS = int(os.environ.get('FCC_PF_WORKERS', '2'))
INTERVAL = float(os.environ.get('FCC_PF_INTERVAL', '0.5'))
LIMIT = int(os.environ.get('FCC_PF_LIMIT', '0'))
SERVICES = ('tv', 'fm', 'am')

# The fields kept from a facility record, as they are named in the response.
KEEP = ('id', 'callSign', 'service', 'serviceCode', 'facilityType', 'status', 'statusDate',
        'licenseExpirationDate', 'frequency', 'rfChannel', 'virtualChannel', 'band',
        'communityCity', 'communityState', 'partyName', 'partyCity', 'partyState',
        'nielsenDma', 'networkAfil', 'authAppIdLMS', 'lmsRenewalId')


class Blocked(Exception):
    pass


refusals = 0
refusals_lock = threading.Lock()


def get(url):
    """GET a JSON document, retrying what is worth retrying."""
    global refusals
    delay = 5
    for attempt in range(8):
        try:
            req = urllib.request.Request(url, headers={'User-Agent': UA, 'Accept': 'application/json'})
            with urllib.request.urlopen(req, timeout=60) as r:
                doc = json.load(r)
            with refusals_lock:
                refusals = 0
            return doc
        except urllib.error.HTTPError as e:
            if e.code == 403:
                with refusals_lock:
                    refusals += 1
                    if refusals >= 5:
                        raise Blocked(f'{refusals} refusals in a row, the last from {url}')
                time.sleep(delay)
            elif e.code == 429 or e.code >= 500:
                time.sleep(delay)
            else:
                raise
        except (urllib.error.URLError, TimeoutError, ConnectionError, json.JSONDecodeError):
            time.sleep(delay)
        delay = min(delay * 2, 120)
    raise RuntimeError(f'gave up on {url}')


def main():
    out_path, summary_path = sys.argv[1], sys.argv[2]
    work, listed = [], {}
    for s in SERVICES:
        doc = get(f'{BASE}/{s}/facility/getall')
        lst = doc['results']['facilityList']
        listed[s] = len(lst)
        if LIMIT:
            lst = lst[:LIMIT]
        work += [(s, f['id'], f.get('activeInd', '')) for f in lst]
    if not work:
        sys.exit('the facility lists are empty')

    stats = {'fetched': 0, 'not_found': 0, 'failed': 0}
    lock = threading.Lock()
    out = open(out_path + '.part', 'w')

    def one(item):
        s, fid, active = item
        t0 = time.monotonic()
        try:
            doc = get(f'{BASE}/{s}/facility/id/{fid}')
        except Blocked:
            raise
        except Exception as e:
            print(f'{s} {fid}: {e}', file=sys.stderr)
            with lock:
                stats['failed'] += 1
            return
        finally:
            time.sleep(max(0.0, INTERVAL - (time.monotonic() - t0)))
        fac = (doc.get('results') or {}).get('facility')
        with lock:
            if not fac:
                stats['not_found'] += 1
                return
            row = {k: str(fac.get(k) or '') for k in KEEP}
            # Renamed, so that the loader can call its list column `service` without its alias
            # shadowing this one (the alias trap in ClickHouse: an alias wins over a source column).
            row['serviceName'] = row.pop('service')
            row['list_service'] = s
            row['activeInd'] = active
            out.write(json.dumps(row) + '\n')
            stats['fetched'] += 1
            if stats['fetched'] % 1000 == 0:
                print(f'{stats["fetched"]} of {len(work)} facilities', file=sys.stderr)

    with concurrent.futures.ThreadPoolExecutor(WORKERS) as pool:
        for f in [pool.submit(one, w) for w in work]:
            f.result()   # re-raises Blocked
    out.close()

    summary = dict(stats, listed=listed, requested=len(work))
    json.dump(summary, open(summary_path, 'w'))
    print(json.dumps(summary), file=sys.stderr)
    # More than half a percent lost means something is wrong with the host or with us, and a
    # directory missing a hundred stations should not replace one that has them.
    if stats['failed'] > len(work) * 0.005:
        sys.exit(f'{stats["failed"]} of {len(work)} facilities could not be fetched')
    os.replace(out_path + '.part', out_path)


if __name__ == '__main__':
    try:
        main()
    except Blocked as e:
        sys.exit(f'publicfiles.fcc.gov is refusing this client: {e}')
