#!/usr/bin/env python3
"""The cms-hpt.txt side of hospital_prices: which websites to ask, and what they said.

    hpt.py seeds <tpafs machine_readable_links.csv> <tracker domains.json> <known hosts file>
        The websites to ask for /cms-hpt.txt, one per line: every hospital host in the two
        public lists and in our own earlier runs, as written and as its bare and www. forms.

    hpt.py parse <run date> <fetch dir> <status file> <domains.tsv> <locations.tsv> <urls.txt>
        Reads what the crawl fetched and writes the rows of hospital_prices_domains and
        hospital_prices_locations, and the distinct MRF URLs to load.

    hpt.py ledger <meta.json> <file_id> <sha256> <member> <url> <fetched_at> <last_modified> <bytes>
        The hospital_prices_files row for one parsed file, as a JSON line.
"""
import csv
import hashlib
import json
import os
import re
import sys
from datetime import datetime, timezone
from urllib.parse import urlparse

csv.field_size_limit(2 ** 31 - 1)

# File hosts, not hospital websites: a cms-hpt.txt is never at the root of a storage bucket or a
# vendor's file service, so asking is a wasted request. They still appear as mrf_url hosts.
NOT_HOSPITAL_SITES = ('blob.core.windows.net', 'amazonaws.com', 'cloudfront.net', 'googleapis.com',
                      'azureedge.net', 'sitecorecloud.io', 'para-hcfs.com', 'craneware.com',
                      'hyvehealthcare.com', 'sharepoint.com', 'dropbox.com', 'box.com',
                      'github.io', 'githubusercontent.com', 'windows.net', 'azurewebsites.net',
                      'cms.gov', 'google.com', 'drive.google.com')
# Second-level domains under which the registrable name has three labels (state.ga.us and so on).
THREE_LABEL_SUFFIXES = ('.us', '.uk', '.au', '.ca')


def registrable(host):
    parts = host.split('.')
    if host.endswith(THREE_LABEL_SUFFIXES) and len(parts) >= 3 and len(parts[-2]) <= 3:
        return '.'.join(parts[-3:])
    return '.'.join(parts[-2:])


def valid_host(h):
    return bool(re.match(r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$', h)) \
        and not re.match(r'^[0-9.]+$', h)


def host_of(url):
    try:
        h = urlparse(url.strip()).hostname
    except ValueError:
        return None
    return h.lower().rstrip('.') if h else None


def seeds(tpafs_csv, tracker_json, known_file):
    hosts = set()
    if os.path.exists(tpafs_csv):
        with open(tpafs_csv, newline='', encoding='utf-8', errors='replace') as f:
            for r in csv.DictReader(f):
                for k in ('machine_readable_page', 'machine_readable_url', 'supplemental_url'):
                    h = host_of(r.get(k) or '')
                    if h:
                        hosts.add(h)
    if os.path.exists(tracker_json):
        with open(tracker_json) as f:
            for d in json.load(f):
                hosts.add(d.lower().strip())
    if os.path.exists(known_file):
        with open(known_file) as f:
            hosts.update(h.strip().lower() for h in f if h.strip())
    out = set()
    for h in hosts:
        if not valid_host(h) or any(h == s or h.endswith('.' + s) for s in NOT_HOSPITAL_SITES):
            continue
        base = registrable(h)
        out.update([h, base, 'www.' + base])
    for h in sorted(out):
        print(h)


# cms-hpt.txt as hospitals write it: 'key: value' lines, a new location at each location-name.
# Seen in the wild besides the template: upper case, underscores for dashes, a space before the
# colon, '=' for ':', and Windows line ends.
_kv = re.compile(r'^\s*([A-Za-z][A-Za-z _-]*?)\s*[:=]\s*(.*?)\s*$')
KEYMAP = {'location-name': 'location_name', 'source-page-url': 'source_page_url',
          'mrf-url': 'mrf_url', 'contact-name': 'contact_name', 'contact-email': 'contact_email'}


def parse_hpt(text):
    entries = []
    cur = None
    for line in text.splitlines():
        m = _kv.match(line)
        if not m:
            continue
        key = m.group(1).strip().lower().replace('_', '-').replace(' ', '-')
        val = m.group(2).strip().strip('"\'')
        k = KEYMAP.get(key)
        if not k:
            continue
        if k == 'location_name' or cur is None or (k in cur and k != 'location_name'):
            cur = {}
            entries.append(cur)
        cur[k] = val
    return [e for e in entries if e.get('mrf_url')]


def tsv(s):
    return str(s).replace('\\', '\\\\').replace('\t', '\\t').replace('\n', '\\n').replace('\r', '\\r')


def parse(run_date, fetch_dir, status_file, domains_out, locations_out, urls_out):
    urls = set()
    seen_final = {}
    seen_content = set()
    with open(status_file, encoding='utf-8', errors='replace') as st, \
            open(domains_out, 'w') as dom, open(locations_out, 'w') as loc:
        for line in st:
            parts = line.rstrip('\n').split('\t')
            if len(parts) < 4:
                continue
            domain, code, final_url, err = parts[0], parts[1], parts[2], '\t'.join(parts[3:])
            code = int(code) if code.isdigit() else 0
            path = os.path.join(fetch_dir, domain)
            content = ''
            if os.path.exists(path):
                with open(path, 'rb') as f:
                    raw = f.read(4 << 20)
                content = raw.decode('utf-8-sig', 'replace') if not raw.startswith((b'\xff\xfe', b'\xfe\xff')) \
                    else raw.decode('utf-16', 'replace')
            entries = parse_hpt(content) if code == 200 else []
            if code == 200 and not entries:
                low = content[:2000].lower()
                err = err or ('an HTML page, not a cms-hpt.txt' if '<html' in low or '<!doctype' in low
                              else 'no mrf-url entries')
            keep = content if entries else ''
            final_host = host_of(final_url) or domain
            dom.write('\t'.join([run_date, domain, tsv(final_url), str(code), tsv(err),
                                 str(len(entries)), tsv(keep)]) + '\n')
            # example.org and www.example.org usually serve the same file, sometimes by
            # redirecting one to the other and sometimes by answering on both: the locations are
            # written once, for the first host that served that exact content (pamhealth.com and
            # www.pamhealth.com listed 71 locations each on 2026-11-27).
            digest = hashlib.sha256(content.encode('utf-8', 'surrogatepass')).hexdigest()
            if not entries or final_host in seen_final or digest in seen_content:
                continue
            seen_final[final_host] = domain
            seen_content.add(digest)
            for i, e in enumerate(entries, 1):
                u = e.get('mrf_url', '').strip()
                if u.startswith('//'):
                    u = 'https:' + u
                elif not re.match(r'^https?://', u, re.I) and u:
                    u = 'https://' + final_host + ('' if u.startswith('/') else '/') + u
                loc.write('\t'.join([run_date, final_host, tsv(e.get('location_name', '')),
                                     tsv(e.get('source_page_url', '')), tsv(u),
                                     tsv(e.get('contact_name', '')), tsv(e.get('contact_email', '')),
                                     str(min(i, 65535))]) + '\n')
                if re.match(r'^https?://[^\s]+$', u, re.I):
                    urls.add(u)
    with open(urls_out, 'w') as f:
        for u in sorted(urls):
            f.write(u + '\n')


def ledger(meta_path, file_id, sha256, member, url, fetched_at, last_modified, nbytes):
    with open(meta_path) as f:
        m = json.load(f)
    row = {
        'file_id': int(file_id), 'sha256': sha256, 'member': member, 'url': url,
        'fetched_at': fetched_at, 'http_last_modified': last_modified or None,
        'bytes': int(nbytes), 'format': m['format'], 'version': m['version'],
        'hospital_name': m['hospital_name'], 'last_updated_on': m['last_updated_on'],
        'last_updated_on_raw': m['last_updated_on_raw'], 'location_names': m['location_names'],
        'addresses': m['addresses'], 'license_number': m['license_number'],
        'license_state': m['license_state'], 'type_2_npis': m['type_2_npis'],
        'attestation': m['attestation'], 'confirm_attestation': m['confirm_attestation'],
        'attester_name': m['attester_name'],
        'general_contract_provisions': m['general_contract_provisions'],
        'header_extra': {str(k): str(v) for k, v in m['header_extra'].items()},
        'rows': m['rows'], 'items': m.get('items', 0), 'payer_plans': m['payer_plans'],
        'error': m['error'], 'parser_version': m['parser_version'],
        'loaded_at': datetime.now(timezone.utc).strftime('%Y-%m-%d %H:%M:%S'),
    }
    print(json.dumps(row, ensure_ascii=False))


def main():
    cmd, args = sys.argv[1], sys.argv[2:]
    if cmd == 'seeds':
        seeds(*args)
    elif cmd == 'parse':
        parse(*args)
    elif cmd == 'ledger':
        ledger(*args)
    else:
        sys.exit(f'unknown command {cmd}')


if __name__ == '__main__':
    main()
