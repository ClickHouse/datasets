#!/usr/bin/env python3
"""The list of every ClickHouse binary there is to load, one JSON line per (version, arch).

    index.py <work-dir> > manifest.jsonl

Two sources, apt first:

  apt     packages.clickhouse.com/deb (the live repository: stable and lts, amd64 and arm64) and
          packages.clickhouse.com/repo-archive/deb (the old repo.yandex.ru tree, moved there in
          2022: stable, lts, prestable and testing, amd64 only). The binary is in
          clickhouse-common-static from 18.x on, and in clickhouse-server-base before that.
  docker  every version tag of yandex/clickhouse-server and clickhouse/clickhouse-server that apt
          does not have: the 1.1.540xx releases of 2016-2017 that predate the archive, and the
          image-only rebuilds (24.3.6.21 to 24.3.6.42 and their like). A three-part tag that is
          an alias of a four-part version (`20.3.13` for `20.3.13.127`) is not a version.

A version listed in several channels (stable and lts, or the live repository and the archive) is
one unit, with every channel it was listed in. If two listings of one (version, arch) disagree on
the package's SHA256 the live repository wins, and the disagreement is printed to stderr.
"""
import json
import lzma
import os
import re
import sys
import urllib.error
import urllib.request

UA = os.environ.get('CHB_UA', 'ClickHouse public datasets (datasets@clickhouse.com)')
BASE = os.environ.get('CHB_PACKAGES', 'https://packages.clickhouse.com')
APT = [  # (index URL, pool base URL, channel, live)
    *[(f'{BASE}/deb/dists/{c}/main/binary-{a}/Packages', f'{BASE}/deb/', c, True)
      for c in ('stable', 'lts') for a in ('amd64', 'arm64')],
    *[(f'{BASE}/repo-archive/deb/{c}/main/Packages', f'{BASE}/repo-archive/deb/{c}/', c, False)
      for c in ('stable', 'lts', 'prestable', 'testing')],
]
DOCKER_REPOS = ['clickhouse/clickhouse-server', 'yandex/clickhouse-server']
PACKAGES = ('clickhouse-common-static', 'clickhouse-server-base')
ARCHES = {'amd64': 'amd64', 'arm64': 'arm64'}
VERSION = re.compile(r'^(\d+)\.(\d+)\.(\d+)(?:\.(\d+))?$')


class _NoAuthOnRedirect(urllib.request.HTTPRedirectHandler):
    # The registry answers a blob request with a redirect to its CDN, which refuses (400) a request
    # that still carries the registry's bearer token.
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        new = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new is not None:
            new.remove_header('Authorization')
        return new


_opener = urllib.request.build_opener(_NoAuthOnRedirect)


def get(url, headers=None):
    req = urllib.request.Request(url, headers={'User-Agent': UA, **(headers or {})})
    with _opener.open(req, timeout=300) as r:
        return r.read()


def stanzas(text):
    for block in text.split('\n\n'):
        d = {}
        for line in block.split('\n'):
            if line and not line[0].isspace() and ':' in line:
                k, v = line.split(':', 1)
                d[k] = v.strip()
        if d:
            yield d


def parse_version(v):
    m = VERSION.match(v)
    if not m:
        return None
    return [int(m.group(1)), int(m.group(2)), int(m.group(3)), int(m.group(4) or 0)]


HUB = 'https://registry-1.docker.io'
# Google's pull-through cache of Docker Hub: anonymous, unrationed, and the same images by the same
# digests, but only the tags someone has pulled through it (938 of clickhouse-server's 3,725 in
# December 2026). From 2026-12-15 Hub put this host behind a Cloudflare challenge - auth.docker.io
# answered 403 "Just a moment..." - and the index died before it reached the new releases.
MIRROR = 'https://mirror.gcr.io'


def registry(repo):
    """(base URL, headers) to read `repo` from: Docker Hub, or its mirror when Hub refuses."""
    try:
        token = json.loads(get('https://auth.docker.io/token?service=registry.docker.io'
                               f'&scope=repository:{repo}:pull'))['token']
        get(f'{HUB}/v2/', {'Authorization': f'Bearer {token}'})
        return HUB, {'Authorization': f'Bearer {token}'}
    except (urllib.error.URLError, ValueError, KeyError) as e:
        print(f'index: Docker Hub refused {repo} ({e}); listing it from {MIRROR}', file=sys.stderr)
        return MIRROR, {}


MANIFESTS = ', '.join(['application/vnd.docker.distribution.manifest.v2+json',
                       'application/vnd.docker.distribution.manifest.list.v2+json',
                       'application/vnd.oci.image.manifest.v1+json',
                       'application/vnd.oci.image.index.v1+json'])


def image_arches(base, auth, repo, tag):
    """The architectures of an image, from its manifest (and, for a single image, its config)."""
    auth = {**auth, 'Accept': MANIFESTS}
    m = json.loads(get(f'{base}/v2/{repo}/manifests/{tag}', auth))
    if 'manifests' in m:
        return sorted({p['platform']['architecture'] for p in m['manifests']
                       if p.get('platform', {}).get('os') == 'linux'})
    cfg = json.loads(get(f'{base}/v2/{repo}/blobs/{m["config"]["digest"]}', auth))
    return [cfg.get('architecture', 'amd64')]


def main():
    work_dir = sys.argv[1]
    units = {}   # (version, arch) -> unit
    for url, pool, channel, live in APT:
        text = get(url).decode('utf-8', 'replace')
        n = 0
        for d in stanzas(text):
            if d.get('Package') not in PACKAGES or d.get('Architecture') not in ARCHES:
                continue
            v = parse_version(d['Version'])
            if v is None:
                print(f'index: unparseable version {d["Version"]!r} in {url}', file=sys.stderr)
                continue
            n += 1
            key = (d['Version'], d['Architecture'])
            u = units.get(key)
            new = dict(version=d['Version'], v=v, arch=d['Architecture'], source='apt',
                       package=d['Package'], url=pool + d['Filename'], size=int(d['Size']),
                       sha256=d.get('SHA256', ''), channels=[channel], live=live)
            if u is None:
                units[key] = new
                continue
            if channel not in u['channels']:
                u['channels'].append(channel)
            # clickhouse-common-static over clickhouse-server-base when a version has both
            # (18.14 shipped both for a while; the binary moved to common-static).
            better = (new['package'] == 'clickhouse-common-static' and u['package'] != new['package']) \
                or (live and not u['live'] and new['package'] == u['package'])
            if new['package'] == u['package'] and new['sha256'] and u['sha256'] \
                    and new['sha256'] != u['sha256']:
                print(f'index: {key} has two different packages ({u["url"]}, {new["url"]})',
                      file=sys.stderr)
            if better:
                new['channels'] = u['channels']
                units[key] = new
        if n == 0:
            sys.exit(f'index: no ClickHouse packages in {url}; refusing to continue')
        print(f'index: {n} packages in {url}', file=sys.stderr)

    apt_versions = {k[0] for k in units}
    four = {v for v in apt_versions if v.count('.') == 3}
    # tag -> architectures, kept between runs: an image is immutable once pushed, and anonymous
    # manifest requests are rationed at 100 an hour, so each tag is looked up once, ever.
    cache_path = os.path.join(work_dir, 'docker_arches.json')
    cache = json.load(open(cache_path)) if os.path.exists(cache_path) else {}
    # Every four-part tag ever listed, not only today's: the mirror lists a subset of the tags, and
    # without this a three-part alias whose four-part tag it lacks (24.3.6 without 24.3.6.42)
    # would load as a version of its own.
    four |= {ref.split(':', 1)[1] for ref in cache if ref.split(':', 1)[1].count('.') == 3}
    for repo in DOCKER_REPOS:
        base, auth = registry(repo)
        tags = json.loads(get(f'{base}/v2/{repo}/tags/list?n=100000', auth))['tags']
        if base == HUB and len(tags) < 500:
            sys.exit(f'index: only {len(tags)} tags for {repo}; the listing looks truncated')
        four |= {t for t in tags if VERSION.match(t) and t.count('.') == 3}
        n = 0
        for t in tags:
            v = parse_version(t)
            if v is None or t in apt_versions:
                continue
            if t.count('.') == 2 and any(f.startswith(t + '.') for f in four):
                continue      # an alias tag
            ref = f'{repo}:{t}'
            if ref not in cache:
                cache[ref] = image_arches(base, auth, repo, t)
                with open(cache_path + '.tmp', 'w') as f:
                    json.dump(cache, f)
                os.replace(cache_path + '.tmp', cache_path)
            for arch in cache[ref]:
                key = (t, arch)
                if key in units or arch not in ARCHES:
                    continue
                n += 1
                units[key] = dict(version=t, v=v, arch=arch, source='docker', package=repo,
                                  url=f'docker://{ref}', size=0, sha256='',
                                  channels=['docker'], live=True)
        print(f'index: {len(tags)} tags in {repo} on {base}, {n} binaries apt does not have',
              file=sys.stderr)

    for u in sorted(units.values(), key=lambda u: (u['v'], u['arch'])):
        u.pop('live')
        print(json.dumps(u))


if __name__ == '__main__':
    main()
