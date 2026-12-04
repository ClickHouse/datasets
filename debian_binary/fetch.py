#!/usr/bin/env python3
"""Download a chunk of Debian binary packages and turn every tar member into a RowBinary row.

    fetch.py --manifest chunk.jsonl --out <dir> --summary summary.jsonl --jobs 6

The manifest is what parse_packages.py emits, one .deb per line. Each package becomes
`<dir>/<n>.rb`, numbered by its position in the manifest, so `cat <dir>/*.rb` is the chunk in
manifest order; a package that failed leaves no file. One summary line per package says what
was read, or why not.

A .deb is an `ar` archive of three members - `debian-binary`, `control.tar.*` and
`data.tar.*` - and the two tarballs are compressed with whichever of xz, zstd, gzip, bzip2 or
nothing dpkg-deb was asked for. All of it is read in one forward pass straight out of the HTTP
response: no temporary .deb, no unpacking to disk, and a member is never held in memory whole.
The biggest packages in the archive are several gigabytes of game data and firmware, and six
workers each buffering one would be most of the machine.

EVERY TAR MEMBER IS A ROW - directories, symlinks, hard links, device nodes - because the
metadata is the point as much as the bytes: a setuid bit, a world-writable directory, a symlink
out of /usr, an owner other than root. `content` is the file's bytes for regular files and empty
for everything else.

CONTENT IS CUT AT 1 GiB. That is ClickHouse's `format_binary_max_string_size`, the longest
String RowBinary will accept, and so the longest value this insert path can carry. A file longer
than that keeps its first 2^30 bytes; `size` is still the real size and `sha256` is still the
hash of the whole file, so `size > length(content)` finds them and the hash still identifies
them.

The .deb itself is checked against the index's SHA256 as it streams, so a truncated download or
a CDN serving a stale object is caught here and the package is retried, not stored short.
"""
import argparse
import concurrent.futures
import hashlib
import json
import os
import struct
import sys
import tarfile
import time
import urllib.error
import urllib.request

UA = os.environ.get("DEB_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
MIRROR = os.environ.get("DEB_MIRROR", "https://deb.debian.org/debian")
CAP = int(os.environ.get("DEB_MAX_CONTENT_BYTES", str(1 << 30)))
# debian_binary_release_files has `release` in front of the key; this is its value, written
# first in every row. Empty for the sid tables, which have no such column.
PREFIX = os.environ.get("DEB_ROW_PREFIX", "")
HEAD = 64           # an ELF64 header is exactly 64 bytes: class, machine, type, entry point
BLOCK = 1 << 20
ZERO_HASH = b"\x00" * 32

TYPES = {
    tarfile.REGTYPE: "file", tarfile.AREGTYPE: "file", tarfile.CONTTYPE: "file",
    tarfile.LNKTYPE: "hardlink", tarfile.SYMTYPE: "symlink", tarfile.CHRTYPE: "char",
    tarfile.BLKTYPE: "block", tarfile.DIRTYPE: "directory", tarfile.FIFOTYPE: "fifo",
}
MODES = {"xz": "r|xz", "gz": "r|gz", "bz2": "r|bz2", "zst": "r|zst", "": "r|"}


def varuint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def s(v):
    if isinstance(v, str):
        # tarfile decodes names with surrogateescape; this gives the archive's own bytes back,
        # so a path that is not UTF-8 is stored as the bytes it is rather than mangled.
        v = v.encode("utf-8", "surrogateescape")
    return varuint(len(v)) + v


class Hashing:
    """Wraps the HTTP response: counts and hashes every byte that passes through."""

    def __init__(self, raw):
        self.raw, self.h, self.md5, self.n = raw, hashlib.sha256(), hashlib.md5(), 0

    def read(self, n):
        b = self.raw.read(n)
        self.h.update(b)
        self.md5.update(b)
        self.n += len(b)
        return b

    def line(self, limit=32):
        out = bytearray()
        while not out.endswith(b"\n"):
            b = self.read(1)
            if not b or len(out) > limit:
                raise IOError("bad header line %r" % bytes(out))
            out += b
        return bytes(out[:-1])

    def exactly(self, n):
        out = bytearray()
        while len(out) < n:
            b = self.read(n - len(out))
            if not b:
                raise IOError("truncated: wanted %d more bytes" % (n - len(out)))
            out += b
        return bytes(out)

    def drain(self):
        while self.read(BLOCK):
            pass


class Member:
    """One ar member, as a file object that cannot read past its end.

    size None is "to the end of the stream", for the last tarball of an old-format .deb.
    """

    def __init__(self, src, size):
        self.src, self.left = src, size
        if size is None:
            self.read = src.read

    def read(self, n=-1):
        if self.left <= 0:
            return b""
        if n is None or n < 0 or n > self.left:
            n = self.left
        b = self.src.read(n)
        if not b:
            raise IOError("truncated ar member: %d bytes missing" % self.left)
        self.left -= len(b)
        return b

    def drain(self):
        while self.read(BLOCK):
            pass


def open_url(url, attempts=4):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            return urllib.request.urlopen(req, timeout=600)
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            last = e
        except Exception as e:                       # noqa: BLE001
            last = e
        time.sleep(2 ** i)
    raise RuntimeError("%s: %s" % (url, last))


def entry_path(member, name):
    # data.tar is rooted at `./`, so `./usr/bin/ls` is installed as /usr/bin/ls; the paths are
    # stored the way dpkg -L prints them. control.tar holds bare names - postinst, md5sums.
    while name.startswith("./"):
        name = name[2:]
    if name == ".":
        name = ""
    if member == "data":
        return "/" + name
    return name or "."


def write_tar(out, key, member, fileobj, mode):
    """Writes one row per tar member. -> (entries, regular files, bytes, truncated files)"""
    entries = files = nbytes = truncated = 0
    with tarfile.open(fileobj=fileobj, mode=mode) as tf:
        for ti in tf:
            kind = TYPES.get(ti.type, "other")
            row = [key, s(member), s(entry_path(member, ti.name)), s(kind),
                   struct.pack("<HII", ti.mode & 0xFFFF, ti.uid & 0xFFFFFFFF,
                               ti.gid & 0xFFFFFFFF),
                   s(ti.uname or ""), s(ti.gname or ""),
                   struct.pack("<I", min(max(int(ti.mtime), 0), 0xFFFFFFFF)),
                   struct.pack("<Q", ti.size if kind == "file" else 0),
                   s(ti.linkname if kind in ("symlink", "hardlink") else "")]
            entries += 1
            if kind != "file":
                out.write(b"".join(row) + s(b"") + s(b"") + ZERO_HASH)
                continue
            files += 1
            nbytes += ti.size
            f = tf.extractfile(ti)
            h = hashlib.sha256()
            first = f.read(min(BLOCK, ti.size)) if ti.size else b""
            h.update(first)
            keep = min(ti.size, CAP)
            truncated += ti.size > CAP
            out.write(b"".join(row) + s(first[:HEAD]) + varuint(keep))
            written = min(len(first), keep)
            out.write(first[:written])
            got = len(first)
            while got < ti.size:
                b = f.read(min(BLOCK, ti.size - got))
                if not b:
                    raise IOError("%s: %d of %d bytes" % (ti.name, got, ti.size))
                h.update(b)
                got += len(b)
                if written < keep:
                    w = b[:keep - written]
                    out.write(w)
                    written += len(w)
            if written != keep:
                raise IOError("%s: wrote %d of %d bytes" % (ti.name, written, keep))
            out.write(h.digest())
    return entries, files, nbytes, truncated


def read_deb(pkg, path):
    url = "%s/%s" % (MIRROR, pkg["filename"])
    resp = open_url(url)
    if resp is None:
        return None
    key = s(pkg["package"]) + s(pkg["version"]) + s(pkg["architecture"])
    if PREFIX:
        key = s(PREFIX) + key
    stats = {"entries": 0, "files": 0, "bytes": 0, "truncated": 0, "members": []}

    def tar(out, part, m, mode):
        e, f, b, t = write_tar(out, key, part, m, mode)
        stats["entries"] += e
        stats["files"] += f
        stats["bytes"] += b
        stats["truncated"] += t

    try:
        src = Hashing(resp)
        magic = src.exactly(8)
        if magic == b"0.939000":
            # THE OLD FORMAT, deb-old(5): dpkg's own until mid-1996, so half of buzz and a few
            # of rex. A line with the version, a line with the length of the first tarball in
            # decimal, then two gzipped tarballs back to back - control, then data.
            if src.line() != b"":
                raise IOError("bad old-format version line")
            n = src.line()
            if not n.isdigit():
                raise IOError("bad old-format control length %r" % n)
            stats["members"] = ["0.939000", "control.tar.gz", "data.tar.gz"]
            with open(path, "wb") as out:
                m = Member(src, int(n))
                tar(out, "control", m, "r|gz")
                m.drain()
                m = Member(src, None)
                tar(out, "data", m, "r|gz")
            src.drain()
            magic = None
        elif magic != b"!<arch>\n":
            raise IOError("not an ar archive")
        with open(path, "ab") as out:
            while magic:
                hdr = src.read(60)
                if not hdr:
                    break
                if len(hdr) < 60:
                    hdr += src.exactly(60 - len(hdr))
                if hdr[58:60] != b"`\n":
                    raise IOError("bad ar member header %r" % hdr)
                name = hdr[0:16].decode("ascii", "replace").strip().rstrip("/")
                size = int(hdr[48:58].decode("ascii").strip())
                stats["members"].append(name)
                m = Member(src, size)
                part = name.split(".", 1)[0]
                if part in ("control", "data") and name.startswith(part + ".tar"):
                    ext = name[len(part) + 5:] if name != part + ".tar" else ""
                    if ext not in MODES:
                        raise IOError("unknown compression in %s" % name)
                    tar(out, part, m, MODES[ext])
                m.drain()
                if size % 2:
                    src.read(1)
        src.drain()
    finally:
        resp.close()
    if pkg.get("size") and src.n != pkg["size"]:
        raise IOError("%d bytes, the index says %d" % (src.n, pkg["size"]))
    if pkg.get("sha256") and src.h.hexdigest() != pkg["sha256"]:
        raise IOError("SHA256 does not match the index")
    if not pkg.get("sha256") and pkg.get("md5") and src.md5.hexdigest() != pkg["md5"]:
        raise IOError("MD5 does not match the index")
    # Measured, not copied from the index: the indexes before sarge (2005) have no SHA256.
    stats["sha256"] = src.h.hexdigest()
    if "data.tar" not in "".join(stats["members"]):
        raise IOError("no data.tar member: %s" % stats["members"])
    return stats


def one(idx, pkg, outdir):
    path = os.path.join(outdir, "%06d.rb" % idx)
    tmp = path + ".part"
    last = None
    for attempt in range(3):
        try:
            stats = read_deb(pkg, tmp)
            if stats is None:
                return dict(pkg, error="404")
            os.rename(tmp, path)
            return dict(pkg, error="", **stats)
        except Exception as e:                   # noqa: BLE001 - one bad package, not the run
            last = e
            time.sleep(5 * (attempt + 1))
        finally:
            if os.path.exists(tmp):
                os.unlink(tmp)
    return dict(pkg, error=str(last)[:500])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--summary", required=True)
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("DEB_JOBS", "6")))
    a = ap.parse_args()

    work = [json.loads(l) for l in open(a.manifest, encoding="utf-8") if l.strip()]
    os.makedirs(a.out, exist_ok=True)
    done = entries = bad = 0
    # Processes, not threads: xz decompression and SHA256 over hundreds of gigabytes is CPU work,
    # and the tar parsing between them would hold the GIL.
    with open(a.summary, "w", encoding="utf-8") as summary, \
            concurrent.futures.ProcessPoolExecutor(max_workers=a.jobs) as pool:
        futures = [pool.submit(one, i, w, a.out) for i, w in enumerate(work)]
        for fut in concurrent.futures.as_completed(futures):
            r = fut.result()
            done += 1
            if r["error"]:
                bad += 1
                print("  %s: %s" % (r["filename"], r["error"]), file=sys.stderr)
            entries += r.get("entries", 0)
            summary.write(json.dumps(r, separators=(",", ":")) + "\n")
    print("%d binary packages, %d entries, %d with problems" % (done, entries, bad),
          file=sys.stderr)


if __name__ == "__main__":
    main()
