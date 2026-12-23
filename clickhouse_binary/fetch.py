#!/usr/bin/env python3
"""Downloads one ClickHouse package or image and extracts its server binary.

    fetch.py '<manifest line>' <out-dir>

writes <out-dir>/binary and <out-dir>/meta.json ({"file_name", "mtime", "digest"}), and removes
everything it downloaded on the way.

Which file is the binary: `usr/bin/clickhouse` if the package has it as a regular file - the
multi-call binary every release since 2017 has been - and otherwise `usr/bin/clickhouse-server`,
which is what the 1.1.540xx images of 2016-2017 ship. In 1.1.54318 to 1.1.54343 both exist and
clickhouse-server is a symlink to clickhouse.

Nothing from a package is run or unpacked to a path the package chooses: the one member is copied
into <out-dir>/binary by this script.

A .deb is checked against the SHA256 its index lists, and a Docker layer against its digest, as
it streams, so a truncated or stale download is retried rather than loaded short. A .deb that
matches its SHA256 and still cannot be read is broken at the source; then the binary comes from
the release's Docker image, and meta.json carries the replacement source, package, url and size.
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tarfile
import time
import urllib.error
import urllib.request

UA = os.environ.get('CHB_UA', 'ClickHouse public datasets (datasets@clickhouse.com)')
CANDIDATES = ('usr/bin/clickhouse', 'usr/bin/clickhouse-server')
MANIFESTS = ', '.join(['application/vnd.docker.distribution.manifest.v2+json',
                       'application/vnd.docker.distribution.manifest.list.v2+json',
                       'application/vnd.oci.image.manifest.v1+json',
                       'application/vnd.oci.image.index.v1+json'])


class _NoAuthOnRedirect(urllib.request.HTTPRedirectHandler):
    # Docker blobs redirect to a CDN that refuses a request still carrying the registry's token.
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        new = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new is not None:
            new.remove_header('Authorization')
        return new


_opener = urllib.request.build_opener(_NoAuthOnRedirect)


def request(url, headers=None):
    """Opens url, waiting out Docker Hub's pull rationing (429) and retrying transient errors."""
    for attempt in range(12):
        try:
            return _opener.open(urllib.request.Request(url, headers={'User-Agent': UA, **(headers or {})}),
                                timeout=300)
        except urllib.error.HTTPError as e:
            if e.code == 429:
                # Anonymous manifest requests are 100 an hour; the window is rolling.
                print(f'fetch: 429 from {url.split("?")[0]}; waiting 10 minutes', file=sys.stderr)
                time.sleep(600)
                continue
            if e.code >= 500 and attempt < 4:
                time.sleep(30 * (attempt + 1))
                continue
            raise
        except (urllib.error.URLError, TimeoutError, ConnectionError):
            if attempt < 4:
                time.sleep(30 * (attempt + 1))
                continue
            raise
    raise RuntimeError(f'gave up on {url}')


def download(url, path, sha256, headers=None):
    """Streams url to path, checking the SHA256 as it goes; three attempts."""
    for attempt in range(3):
        h = hashlib.sha256()
        with request(url, headers) as r, open(path, 'wb') as f:
            while True:
                buf = r.read(1 << 20)
                if not buf:
                    break
                h.update(buf)
                f.write(buf)
        if not sha256 or h.hexdigest() == sha256:
            return
        print(f'fetch: {url} has SHA256 {h.hexdigest()}, the index says {sha256}; retrying',
              file=sys.stderr)
        time.sleep(30)
    sys.exit(f'fetch: {url} never matched its SHA256')


def extract(tar, out_dir):
    """Copies the binary out of a tar stream. Returns (file_name, mtime) or None."""
    found = {}
    for m in tar:
        name = m.name[2:] if m.name.startswith('./') else m.name
        if name in CANDIDATES and m.isfile():
            dest = os.path.join(out_dir, 'binary.' + os.path.basename(name))
            with tar.extractfile(m) as src, open(dest, 'wb') as dst:
                shutil.copyfileobj(src, dst, 1 << 20)
            if os.path.getsize(dest) != m.size:
                sys.exit(f'fetch: {name} came out {os.path.getsize(dest)} bytes, the tar says {m.size}')
            found[name] = int(m.mtime)
    for name in CANDIDATES:
        if name in found:
            base = os.path.basename(name)
            os.replace(os.path.join(out_dir, 'binary.' + base), os.path.join(out_dir, 'binary'))
            for other in found:
                if other != name:
                    os.remove(os.path.join(out_dir, 'binary.' + os.path.basename(other)))
            return base, found[name]
    return None


class BrokenPackage(Exception):
    """A .deb that matches its index's SHA256 and still cannot be read: broken at the source."""


def fetch_deb(unit, out_dir):
    deb = os.path.join(out_dir, 'package.deb')
    download(unit['url'], deb, unit['sha256'])
    p = subprocess.Popen(['dpkg-deb', '--fsys-tarfile', deb], stdout=subprocess.PIPE)
    try:
        with tarfile.open(fileobj=p.stdout, mode='r|') as tar:
            got = extract(tar, out_dir)
    except tarfile.TarError as e:
        p.kill()
        raise BrokenPackage(f'{unit["url"]}: {e}')
    finally:
        p.stdout.close()
    if p.wait() != 0:
        raise BrokenPackage(f'dpkg-deb could not read {unit["url"]}')
    os.remove(deb)
    if got is None:
        sys.exit(f'fetch: no ClickHouse binary in {unit["url"]}')
    return got + ('sha256:' + unit['sha256'],)


def fetch_docker(unit, out_dir):
    repo, tag = unit['url'][len('docker://'):].rsplit(':', 1)
    # Docker Hub, or Google's pull-through cache of it when Hub refuses this host (a Cloudflare
    # challenge from 2026-12-15): the same images under the same digests, so the layer digest
    # checks below hold either way.
    try:
        with request(f'https://auth.docker.io/token?service=registry.docker.io&scope=repository:{repo}:pull') as r:
            token = json.load(r)['token']
        base, auth = 'https://registry-1.docker.io', {'Authorization': f'Bearer {token}', 'Accept': MANIFESTS}
        with request(f'{base}/v2/{repo}/manifests/{tag}', auth) as r:
            m = json.load(r)
    except (urllib.error.URLError, ValueError, KeyError) as e:
        print(f'fetch: Docker Hub refused {repo}:{tag} ({e}); using mirror.gcr.io', file=sys.stderr)
        base, auth = 'https://mirror.gcr.io', {'Accept': MANIFESTS}
        with request(f'{base}/v2/{repo}/manifests/{tag}', auth) as r:
            m = json.load(r)
    if 'manifests' in m:
        digests = [x['digest'] for x in m['manifests']
                   if x.get('platform', {}).get('architecture') == unit['arch']
                   and x.get('platform', {}).get('os') == 'linux']
        if not digests:
            sys.exit(f'fetch: {repo}:{tag} has no linux/{unit["arch"]} image')
        digest = digests[0]
        with request(f'{base}/v2/{repo}/manifests/{digest}', auth) as r:
            m = json.load(r)
    else:
        digest = m.get('config', {}).get('digest', '')
    # From the top layer down: the first layer that has the binary has the one the image runs.
    for layer in reversed(m['layers']):
        blob = os.path.join(out_dir, 'layer')
        download(f'{base}/v2/{repo}/blobs/{layer["digest"]}', blob,
                 layer['digest'].split(':', 1)[1], auth)
        with tarfile.open(blob, mode='r:*') as tar:
            got = extract(tar, out_dir)
        os.remove(blob)
        if got is not None:
            return got + (digest,)
    sys.exit(f'fetch: no ClickHouse binary in any layer of {repo}:{tag}')


def main():
    unit, out_dir = json.loads(sys.argv[1]), sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)
    meta = {}
    if unit['source'] == 'docker':
        name, mtime, digest = fetch_docker(unit, out_dir)
    else:
        try:
            name, mtime, digest = fetch_deb(unit, out_dir)
        except BrokenPackage as e:
            # The published .deb is itself damaged - 22.7.5.13 amd64 is 47,958,598 bytes, matching
            # its index, while its data member declares 268,280,912 - so no retry can help. The
            # release's Docker image carries the same build; take the binary from there, and say
            # so in the versions row.
            image = f'docker://clickhouse/clickhouse-server:{unit["version"]}'
            print(f'fetch: {e}; taking the binary from {image} instead', file=sys.stderr)
            for f in os.listdir(out_dir):
                os.remove(os.path.join(out_dir, f))
            name, mtime, digest = fetch_docker(dict(unit, url=image), out_dir)
            meta = dict(source='docker', package='clickhouse/clickhouse-server', url=image, size=0)
    with open(os.path.join(out_dir, 'meta.json'), 'w') as f:
        json.dump(dict(meta, file_name=name, mtime=mtime, digest=digest), f)


if __name__ == '__main__':
    main()
