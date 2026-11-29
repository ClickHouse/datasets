#!/usr/bin/env python3
"""Insurer tables of contents (Transparency in Coverage) into rows.

    toc.py parse <source> <edition> <url> <member> <path> <fetched_at> <raw_key> \
                 <toc.tsv> <plans.tsv> <indexes.jsonl>
        One index document - the CMS table-of-contents JSON, or Aetna's file metadata - read as
        a stream (Anthem's is 11.5 GB gzipped), its rows appended to the two TSVs and its
        payer_prices_indexes row appended to the JSONL. A document that cannot be read to the end
        still gets its index row, with the error, and none of its rows are left in the TSVs.

    toc.py uhc <blobs.json> <index_urls.txt> <listing.tsv>
        UnitedHealthcare's blob listing: prints the edition, writes the index URLs to fetch and the
        size of every rate file the listing names.

    toc.py files <source> <edition> <toc.tsv> <listing.tsv|-> <files.tsv> [<head threads>]
        The distinct files of an edition with how often they are referenced, sized from the
        listing where it has them and by HEAD otherwise, as payer_prices_files rows.

Standard library only, like hospital_prices/mrf.py, whose streaming JSON reader this repeats.
"""
import gzip
import hashlib
import json
import os
import re
import sys
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime

UA = os.environ.get('PP_UA', 'ClickHouse public datasets (datasets@clickhouse.com; payer price transparency)')


class JsonItems:
    """Streams a top-level JSON object: ('item', key, element) for each element of the arrays named
    in `streamed`, ('field', key, value) for every other member. Memory is bounded by the largest
    element, not the document."""

    def __init__(self, text, streamed):
        self.f, self.buf, self.pos, self.eof = text, '', 0, False
        self.dec = json.JSONDecoder()
        self.streamed = set(streamed)

    def _fill(self, need=1):
        while len(self.buf) - self.pos < need and not self.eof:
            chunk = self.f.read(1 << 22)
            if not chunk:
                self.eof = True
                break
            self.buf = self.buf[self.pos:] + chunk
            self.pos = 0

    def _peek(self):
        while True:
            self._fill()
            n = len(self.buf)
            while self.pos < n and self.buf[self.pos] in ' \t\r\n':
                self.pos += 1
            if self.pos < n or self.eof:
                return self.buf[self.pos] if self.pos < n else ''

    def _expect(self, ch):
        c = self._peek()
        if c != ch:
            raise ValueError(f'expected {ch!r}, found {c!r}')
        self.pos += 1

    def _value(self):
        self._peek()
        while True:
            try:
                v, end = self.dec.raw_decode(self.buf, self.pos)
            except json.JSONDecodeError:
                if self.eof:
                    raise
                self._fill(max((len(self.buf) - self.pos) * 2, 1 << 22))
                continue
            if end == len(self.buf) and not self.eof:
                self._fill(len(self.buf) - self.pos + (1 << 16))
                continue
            self.pos = end
            return v

    def __iter__(self):
        self._expect('{')
        if self._peek() == '}':
            return
        while True:
            key = self._value()
            self._expect(':')
            if key in self.streamed and self._peek() == '[':
                self.pos += 1
                if self._peek() == ']':
                    self.pos += 1
                else:
                    while True:
                        yield 'item', key, self._value()
                        c = self._peek()
                        self.pos += 1
                        if c == ']':
                            break
                        if c != ',':
                            raise ValueError(f'expected , or ] in {key}, found {c!r}')
            else:
                yield 'field', key, self._value()
            c = self._peek()
            self.pos += 1
            if c == '}':
                return
            if c != ',':
                raise ValueError(f'expected , or }} after {key}, found {c!r}')


_tsv_tr = str.maketrans({'\\': '\\\\', '\t': '\\t', '\n': '\\n', '\r': '\\r', '\0': '\\0'})
_lit_tr = str.maketrans({'\\': '\\\\', "'": "\\'", '\t': '\\t', '\n': '\\n', '\r': '\\r', '\0': '\\0'})


def tsv(v):
    return text(v).translate(_tsv_tr)


_untsv = re.compile(r'\\(.)')
_untsv_map = {'t': '\t', 'n': '\n', 'r': '\r', '0': '\0', '\\': '\\'}


def untsv(s):
    return _untsv.sub(lambda m: _untsv_map.get(m.group(1), m.group(1)), s)


def lit(s):
    return "'" + s.translate(_lit_tr) + "'"


def text(v):
    if v is None:
        return ''
    if isinstance(v, str):
        return v.strip()
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return str(v)
    return json.dumps(v, ensure_ascii=False, separators=(',', ':'))


def url_key(u):
    return u.split('?', 1)[0].strip()


def index_id(source, edition, key, member):
    h = hashlib.sha256('\0'.join([source, edition, key, member]).encode()).digest()
    return int.from_bytes(h[:8], 'big')


def open_doc(path, member):
    import io
    import zipfile
    if member:
        raw = zipfile.ZipFile(path).open(member)
    else:
        raw = open(path, 'rb')
        if raw.read(2) == b'\x1f\x8b':
            raw.seek(0)
            raw = gzip.GzipFile(fileobj=raw)
        else:
            raw.seek(0)
    return io.TextIOWrapper(io.BufferedReader(raw, 1 << 20), encoding='utf-8-sig', errors='replace')


PLAN_KEYS = ('plan_name', 'plan_id_type', 'plan_id', 'plan_market_type', 'issuer_name', 'plan_sponsor_name')
# Aetna's metadata spells the same fields in camel case.
AETNA_PLAN = {'planName': 'plan_name', 'planIdType': 'plan_id_type', 'planId': 'plan_id',
              'planMarketType': 'plan_market_type', 'issuerName': 'issuer_name',
              'planSponsorName': 'plan_sponsor_name'}


def plan_row(prefix, p):
    if not isinstance(p, dict):
        p = {'_': p}
    p = {AETNA_PLAN.get(k, k): v for k, v in p.items()}
    extra = '{' + ','.join(lit(k) + ':' + lit(text(v)) for k, v in p.items() if k not in PLAN_KEYS) + '}'
    return prefix + '\t' + '\t'.join(tsv(p.get(k)) for k in PLAN_KEYS) + '\t' + extra + '\n'


# Query parameters that make a link a signed, expiring one: CloudFront (Anthem, Cigna), S3, Azure SAS.
_signed = re.compile(r'(?i)[?&](signature|x-amz-signature|x-amz-credential|sig|key-pair-id|expires)=')
# One signed link per file, for the HEAD that sizes it - the link without its signature is refused.
SIGNED_SAMPLE = {}


def file_row(prefix, file_type, f):
    """A signed link is stored as its key only: its signature is a temporary access token, ~470
    random bytes on every one of Anthem's references, worthless after a month and incompressible.
    The documents as published, signatures and all, are kept in the raw archive."""
    if not isinstance(f, dict):
        f = {'location': f}
    loc = text(f.get('location'))
    key = url_key(loc)
    if _signed.search(loc):
        SIGNED_SAMPLE.setdefault(key, loc)
        loc = ''
    name = key.rstrip('/').rsplit('/', 1)[-1]
    return prefix + '\t' + '\t'.join([file_type, tsv(f.get('description')), tsv(loc), tsv(key), tsv(name)]) + '\n'


def parse(source, edition, url, member, path, fetched_at, raw_key, toc_out, plans_out, idx_out):
    sha = hashlib.sha256()
    nbytes = 0
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 22), b''):
            sha.update(chunk)
            nbytes += len(chunk)
    if member:
        import zipfile
        nbytes = zipfile.ZipFile(path).getinfo(member).file_size
        with zipfile.ZipFile(path).open(member) as m:
            sha = hashlib.sha256()
            for chunk in iter(lambda: m.read(1 << 22), b''):
                sha.update(chunk)
    iid = index_id(source, edition, url_key(url), member)
    row = {'source': source, 'edition': edition, 'index_id': iid, 'url': url, 'url_key': url_key(url),
           'member': member, 'fetched_at': fetched_at, 'bytes': nbytes, 'sha256': sha.hexdigest(),
           'format': '', 'reporting_entity_name': '', 'reporting_entity_type': '',
           'last_updated_on': '', 'version': '', 'structures': 0, 'rows': 0, 'raw_key': raw_key,
           'error': ''}
    toc = open(toc_out, 'a')
    plans = open(plans_out, 'a')
    toc_start, plans_start = toc.tell(), plans.tell()
    rows = 0
    try:
        with open_doc(path, member) as t:
            for kind, key, v in JsonItems(t, ('reporting_structure', 'files')):
                if kind == 'field':
                    if key in ('reporting_entity_name', 'reporting_entity_type', 'last_updated_on', 'version'):
                        row[key] = text(v)
                    continue
                row['structures'] += 1
                prefix = f'{source}\t{edition}\t{iid}\t{row["structures"]}'
                if key == 'files':
                    # Aetna: one file, its plans and its entity on the item itself.
                    row['format'] = 'aetna_metadata'
                    row['reporting_entity_name'] = row['reporting_entity_name'] or text(v.get('reportingEntityName'))
                    row['reporting_entity_type'] = row['reporting_entity_type'] or text(v.get('reportingEntityType'))
                    schema = text(v.get('fileSchema')).upper()
                    ftype = 'allowed_amount' if 'ALLOWED' in schema else 'in_network'
                    loc = url.rsplit('/', 1)[0] + '/' + text(v.get('filePath')).lstrip('/')
                    toc.write(file_row(prefix, ftype, {'location': loc, 'description': v.get('fileName')}))
                    rows += 1
                    for p in v.get('reportingPlans') or []:
                        plans.write(plan_row(prefix, p))
                    continue
                row['format'] = 'cms_toc'
                if not isinstance(v, dict):
                    continue
                for p in v.get('reporting_plans') or []:
                    plans.write(plan_row(prefix, p))
                for f in v.get('in_network_files') or []:
                    toc.write(file_row(prefix, 'in_network', f))
                    rows += 1
                aa = v.get('allowed_amount_file')
                # The schema has one object; HCSC writes a list of them.
                for f in (aa if isinstance(aa, list) else [aa] if aa else []):
                    toc.write(file_row(prefix, 'allowed_amount', f))
                    rows += 1
    except Exception as e:  # the document's fault: record it, keep none of its rows
        toc.flush()
        plans.flush()
        toc.truncate(toc_start)
        plans.truncate(plans_start)
        toc.seek(toc_start)
        plans.seek(plans_start)
        row['error'] = f'{type(e).__name__}: {e}'[:1000]
        rows = 0
    toc.close()
    plans.close()
    row['rows'] = rows
    with open(idx_out, 'a') as f:
        f.write(json.dumps(row, ensure_ascii=False) + '\n')


def uhc(blobs_json, urls_out, listing_out):
    blobs = json.load(open(blobs_json))['blobs']
    editions = sorted({b['name'][:10] for b in blobs if re.match(r'^\d{4}-\d{2}-\d{2}_', b['name'])})
    if not editions:
        sys.exit('no dated blobs in the listing')
    edition = editions[-1]
    with open(urls_out, 'w') as u, open(listing_out, 'w') as l:
        for b in blobs:
            n = b['name']
            if not n.startswith(edition + '_'):
                continue
            if n.endswith('_index.json'):
                u.write(b['downloadUrl'] + '\n')
                continue
            ftype = 'in_network' if 'in-network' in n else 'allowed_amount' if 'allowed-amounts' in n \
                else 'prescription_drugs' if 'prescription-drugs' in n else 'other'
            l.write('\t'.join([url_key(b['downloadUrl']), n, ftype, str(int(b['size']))]) + '\n')
    print(edition)


def head(url):
    # An index entry with no location at all is a fact about the index (HCSC Illinois has one,
    # 2026-11) and is kept as a file with no size; there is nothing to ask.
    if not re.match(r'^https?://', url or '', re.I):
        return 0, '', '', ''
    req = urllib.request.Request(url, method='HEAD', headers={'User-Agent': UA})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                lm = r.headers.get('Last-Modified')
                lm = parsedate_to_datetime(lm).astimezone(timezone.utc).strftime('%Y-%m-%d %H:%M:%S') if lm else ''
                return r.status, r.headers.get('Content-Length', ''), (r.headers.get('ETag') or '').strip(), lm
        except urllib.error.HTTPError as e:
            if e.code < 500:
                return e.code, '', '', ''
        except Exception:
            pass
    return 0, '', '', ''


def files(source, edition, toc_tsv, listing_tsv, out, threads='16', signed_tsv='-'):
    # toc.tsv columns: source, edition, index_id, structure, file_type, description, file_url,
    # file_key, file_name - escaped for TabSeparated, so unescaped here before use. file_url is
    # empty for a signed link; signed_tsv has one usable link for each of those.
    refs, sample, ftype, name = {}, {}, {}, {}
    with open(toc_tsv) as f:
        for line in f:
            p = line.rstrip('\n').split('\t')
            if p[0] != source or p[1] != edition:
                continue
            key = untsv(p[7])
            refs[key] = refs.get(key, 0) + 1
            if key not in sample:
                sample[key] = untsv(p[6]) or key
            ftype.setdefault(key, p[4])
            name.setdefault(key, untsv(p[8]))
    if signed_tsv != '-' and os.path.exists(signed_tsv):
        with open(signed_tsv) as f:
            for line in f:
                k, u = line.rstrip('\n').split('\t', 1)
                sample[k] = u
    listed = {}
    if listing_tsv != '-' and os.path.exists(listing_tsv):
        with open(listing_tsv) as f:
            for line in f:
                k, n, t, size = line.rstrip('\n').split('\t')
                listed[k] = (n, t, size)
    keys = sorted(set(refs) | set(listed))
    todo = [k for k in keys if k not in listed]
    results = {}
    with ThreadPoolExecutor(int(threads)) as ex:
        for k, r in zip(todo, ex.map(lambda k: head(sample[k]), todo)):
            results[k] = r
    with open(out, 'w') as o:
        for k in keys:
            if k in listed:
                n, t, size = listed[k]
                vals = [k, n, t, str(refs.get(k, 0)), size, '', '\\N', '0', 'listing', k]
            else:
                status, size, etag, lm = results[k]
                vals = [k, name[k], ftype[k], str(refs[k]), size or '\\N', etag, lm or '\\N', str(status), 'head', sample[k]]
            o.write('\t'.join([source, edition] + [v if v in ('\\N',) else tsv(v) for v in vals]) + '\n')
    print(f'{len(keys)} files, {len(todo)} sized by HEAD', file=sys.stderr)


def parse_many(source, edition, docs_tsv, raw_key, toc_out, plans_out, idx_out, signed_out):
    """parse, for every line of docs_tsv: url, member, local path, fetched_at. UnitedHealthcare
    has 68,757 index documents an edition; one process for all of them, not one each. signed_out
    gets one signed link per file whose links are signed (key<TAB>link), for sizing it."""
    n = 0
    with open(docs_tsv) as f:
        for line in f:
            url, member, path, fetched = line.rstrip('\n').split('\t')
            parse(source, edition, url, member, path, fetched, raw_key, toc_out, plans_out, idx_out)
            n += 1
    with open(signed_out, 'w') as o:
        for k, u in SIGNED_SAMPLE.items():
            o.write(k + '\t' + u + '\n')
    print(f'{n} documents, {len(SIGNED_SAMPLE)} files with signed links', file=sys.stderr)


def main():
    cmd, args = sys.argv[1], sys.argv[2:]
    {'parse': parse, 'parse-many': parse_many, 'uhc': uhc, 'files': files}.get(
        cmd, lambda *a: sys.exit(f'unknown command {cmd}'))(*args)


if __name__ == '__main__':
    main()
