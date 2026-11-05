#!/usr/bin/env python3
"""Stream one `textusenet-backup` tarball into RowBinary chunks for usenet_text_articles.

A tarball is one top-level hierarchy (`rec.tar.gz`, `de.tar.gz`) holding a news spool:
`<hierarchy>/<rest of the group>/.art<N>`, one RFC-822 article per file. The group a file
was filed under is its directory with the slashes turned back into dots.

    usenet/text_convert.py <tarball> <hierarchy> <outdir> [rows per chunk] [bytes per chunk]

Writes `<outdir>/chunk-00000.bin` ... and prints each path to stdout as it is completed, so
the caller can insert and delete a chunk while the next one is still being written - the
point of chunking at all, since `rec.tar.gz` is 408 GB compressed and will not fit anywhere
as one file.

AND WAITS FOR THE CALLER TO KEEP UP. Only one short line goes down the pipe per chunk, so the
pipe is never what blocks this: measured on 24hoursupport.tar.gz, the parse wrote 48 GB of
chunks in 122 seconds while the insert drained about half that. Left alone it would run a few
hundred gigabytes ahead, and `rec.tar.gz` expands to roughly 1.2 TB - more disk than there is.
The caller deletes each chunk once it is in, so the number of chunk files still on disk is
the backpressure signal, and a new one is not started until that falls below
USENET_TEXT_MAX_PENDING_CHUNKS. A one-line `tarball=... articles=... chunks=...` tally goes to stderr at the end.

ROWBINARY, NOT TSV. Bodies are arbitrary bytes - 2000s Usenet in a dozen national encodings,
with raw \\t, \\r and \\n in them - and TSV would need every one of them escaped and unescaped
again. RowBinary is length-prefixed, so the bytes pass through untouched, and it is the
faster of the two to write. LowCardinality columns are plain Strings on the wire.

CRLF, NOT LF. 99.98% of these articles separate headers from body with \\r\\n\\r\\n: a spool
written by news servers talking NNTP, where CRLF is the protocol's line ending. Splitting on
\\n\\n alone finds no separator and reads the entire body as headers. The CRs are the wire
protocol's, not the author's, so the body is written back out with plain \\n - otherwise every
line of every body ends in one and no multi-line pattern ever matches.

THE TAR IS PARSED HERE RATHER THAN BY `tarfile`. These are spools of millions of tiny files -
2.8 KB on average - and `tarfile` in streaming mode (`r|gz`) re-slices its decompression
buffer on every read, five reads per member. Measured on `triangle.tar.gz`: 78 of 113 seconds
inside `_Stream._read`, 2,800 articles a second, which over this archive is four days of
nothing but untarring. The format is 512-byte headers and padded data, so it is read directly
off a pipe from `pigz` instead, which also puts the decompression on another core.
"""
import sys, os, re, time, subprocess, calendar, email.utils, email.header
from shutil import which as _which

COLUMNS = 17

def varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)

def s(b):
    """A RowBinary String: varint length, then the bytes."""
    n = len(b)
    if n < 0x80:
        return bytes((n,)) + b
    return varint(n) + b

def arr(items):
    return varint(len(items)) + b''.join(s(i) for i in items)

# The Date header, the way almost all of them are written: "Tue, 02 Sep 2003 20:37:48 GMT"
# or with a numeric zone. email.utils.parsedate_to_datetime handles every variant but costs
# about 25 us a call, which over a billion articles is seven hours of nothing but dates.
MONTHS = {m: i for i, m in enumerate(
    ('jan','feb','mar','apr','may','jun','jul','aug','sep','oct','nov','dec'), 1)}
FAST_DATE = re.compile(
    rb'^(?:[A-Za-z]{3},\s*)?(\d{1,2})\s+([A-Za-z]{3})\s+(\d{2,4})\s+'
    rb'(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([+-]\d{4})?')

def parse_date(v):
    """Seconds since the epoch, UTC, or 0 when the header cannot be read."""
    m = FAST_DATE.match(v)
    if m:
        try:
            day = int(m[1]); mon = MONTHS[m[2].lower().decode()]; year = int(m[3])
            if year < 70: year += 2000
            elif year < 100: year += 1900
            hh = int(m[4]); mm = int(m[5]); ss = int(m[6] or 0)
            t = calendar.timegm((year, mon, day, hh, mm, ss, 0, 0, 0))
            z = m[7]
            if z:
                off = (int(z[1:3]) * 3600 + int(z[3:5]) * 60) * (-1 if z[0:1] == b'-' else 1)
                t -= off
            return t if 0 < t < 4102444800 else 0      # reject pre-1970 and past 2100
        except Exception:
            pass
    try:
        d = email.utils.parsedate_to_datetime(v.decode('latin-1'))
        t = int(d.timestamp()) if d.tzinfo else calendar.timegm(d.timetuple())
        return t if 0 < t < 4102444800 else 0
    except Exception:
        return 0

# Which client posted it. Three spellings of the same thing across twenty years of newsreaders;
# the first one present wins, in the order modern articles prefer.
AGENT_KEYS = (b'user-agent', b'x-newsreader', b'x-mailer', b'x-http-useragent')

def mime_decode(v):
    """RFC 2047 `=?iso-8859-1?Q?Gr=FC=DFe?=` -> the UTF-8 it stands for.

    Only for headers that are *defined* to carry it - subject, from, organization, sender -
    and never for the body, whose encoding is only described by Content-Type and is left as
    it arrived. Without this, every subject in `de`, `it` and `japan` reads as mojibake.
    Malformed encoded-words are common in spam; those are kept as they were written."""
    if b'=?' not in v:
        return v
    try:
        return str(email.header.make_header(
            email.header.decode_header(v.decode('latin-1')))).encode('utf-8')
    except Exception:
        return v

def headers(head):
    """{lowercase name: value} for one article, continuation lines folded in.

    First occurrence wins: a forged or relayed article can carry two `From:` lines and the
    first is the one the reader's own software would have shown."""
    h = {}
    key = None
    for line in head.split(b'\n'):
        if line[:1] in (b' ', b'\t'):
            if key is not None:
                h[key] += b' ' + line.strip()
            continue
        i = line.find(b':')
        if i <= 0:
            key = None
            continue
        key = line[:i].lower()
        if key in h:
            key = None
        else:
            h[key] = line[i + 1:].strip()
    return h

SPLIT_COMMA = re.compile(rb'\s*,\s*')
MSGID = re.compile(rb'<[^<>\s]+>')

GZIP = ['pigz', '-dc'] if _which('pigz') else ['gzip', '-dc']

def tar_members(tar_path):
    """Yield (name, bytes) for every regular file in a gzipped tar, in archive order.

    A ustar header is 512 bytes: the name at 0, the size as octal at 124, the type at 156,
    and a `prefix` at 345 that long paths are split across. Data follows, padded up to the
    next multiple of 512. Two zero blocks end the archive. GNU's long-name entry (type 'L')
    is a member whose *data* is the name of the one after it."""
    proc = subprocess.Popen(GZIP + [tar_path], stdout=subprocess.PIPE, bufsize=0)
    f = proc.stdout
    read = f.read
    longname = None
    try:
        while True:
            hdr = read(512)
            while len(hdr) < 512:                      # a pipe may hand back a short read
                more = read(512 - len(hdr))
                if not more:
                    return
                hdr += more
            if hdr[0] == 0:                            # the end-of-archive blocks
                return
            typ = hdr[156:157]
            raw = hdr[124:136].rstrip(b'\0 ')
            size = int(raw, 8) if raw else 0
            padded = (size + 511) & ~511
            if typ == b'L':
                longname = read_exact(read, padded)[:size].rstrip(b'\0').decode('utf-8', 'replace')
                continue
            if longname is not None:
                name, longname = longname, None
            else:
                name = hdr[:100].rstrip(b'\0').decode('utf-8', 'replace')
                prefix = hdr[345:500].rstrip(b'\0')
                if prefix:
                    name = prefix.decode('utf-8', 'replace') + '/' + name
            data = read_exact(read, padded)
            if typ in (b'0', b'\0'):                   # a regular file; skip dirs and links
                yield name, data[:size]
    finally:
        f.close()
        if proc.wait() not in (0, -13):                # -13 is the SIGPIPE from closing early
            raise SystemExit('%s failed on %s' % (GZIP[0], tar_path))

def read_exact(read, n):
    b = read(n)
    if len(b) < n:
        parts = [b]
        got = len(b)
        while got < n:
            more = read(n - got)
            if not more:
                break
            parts.append(more); got += len(more)
        b = b''.join(parts)
    return b


# How many completed-but-not-yet-inserted chunks to allow before pausing the parse.
MAX_PENDING = int(os.environ.get('USENET_TEXT_MAX_PENDING_CHUNKS', '3'))

def wait_for_room(outdir):
    """Block until the caller has inserted and deleted enough chunks to make room."""
    waited = 0
    while len([f for f in os.listdir(outdir)
               if f.startswith('chunk-') and f.endswith('.bin')]) >= MAX_PENDING:
        time.sleep(2)
        waited += 2
        if waited % 600 == 0:
            print('waiting %d s for the insert to catch up' % waited, file=sys.stderr)

def convert(tar_path, hierarchy, outdir, chunk_rows, chunk_bytes):
    os.makedirs(outdir, exist_ok=True)
    hier = hierarchy.encode()
    buf = bytearray()
    n = total = chunks = undated = 0
    written = 0
    nogroup = 0
    out = None
    path = None

    def close_chunk():
        nonlocal out, buf, n, chunks, written
        if out is None:
            return
        out.write(buf); buf.clear()
        out.close(); out = None
        print(path, flush=True)
        chunks += 1
        n = 0
        written = 0

    for name, data in tar_members(tar_path):
        if not name.rsplit('/', 1)[-1].startswith('.art'):
            continue                      # `.db`, `.overview` and friends: the spool's own index

        i = data.find(b'\r\n\r\n')
        if i >= 0:
            head, body = data[:i], data[i + 4:]
        else:
            i = data.find(b'\n\n')
            if i >= 0:
                head, body = data[:i], data[i + 2:]
            else:
                head, body = data, b''
        h = headers(head.replace(b'\r\n', b'\n'))

        groups = [g for g in SPLIT_COMMA.split(h.get(b'newsgroups', b'')) if g]
        if not groups:
            nogroup += 1
        date = parse_date(h.get(b'date', b''))
        if not date:
            undated += 1
        agent = b''
        for k in AGENT_KEYS:
            if k in h:
                agent = h[k]; break
        try:
            lines = int(h.get(b'lines', b'').split()[0])
        except Exception:
            lines = -1

        if out is None:
            wait_for_room(outdir)
            path = os.path.join(outdir, 'chunk-%05d.bin' % chunks)
            out = open(path, 'wb')

        buf += (
            s(groups[0] if groups else b'')                      # newsgroup
            + arr(groups)                                        # newsgroups
            + date.to_bytes(4, 'little')                         # date
            + s(mime_decode(h.get(b'from', b'')))
            + s(mime_decode(h.get(b'subject', b'')))
            + s(h.get(b'message-id', b''))
            + arr(MSGID.findall(h.get(b'references', b'')))      # references
            + s(mime_decode(h.get(b'organization', b'')))
            + s(mime_decode(h.get(b'sender', b'')))
            + s(agent)                                           # user_agent
            + s(h.get(b'content-type', b''))
            + s(h.get(b'path', b''))                             # route
            + lines.to_bytes(4, 'little', signed=True)           # declared_lines
            + s(body.replace(b'\r\n', b'\n'))          # see 'CRLF, NOT LF' above
            + s(hier)                                            # hierarchy
            + s(name.rsplit('/', 1)[0].replace('/', '.').encode())   # spool_group
            + s(name.encode())                                   # path
        )
        n += 1; total += 1
        # Either limit closes the chunk. Rows alone is not enough: at 175 KiB an article,
        # which is what `su.*` averages, 4 M rows is a 700 GB file.
        if n >= chunk_rows or written + len(buf) >= chunk_bytes:
            close_chunk()
        elif len(buf) > (1 << 26):
            written += len(buf)
            out.write(buf); buf.clear()

    close_chunk()
    print('tarball=%s articles=%d chunks=%d undated=%d no_newsgroups=%d'
          % (os.path.basename(tar_path), total, chunks, undated, nogroup), file=sys.stderr)

if __name__ == '__main__':
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    convert(sys.argv[1], sys.argv[2], sys.argv[3],
            int(sys.argv[4]) if len(sys.argv) > 4 else 4_000_000,
            int(sys.argv[5]) if len(sys.argv) > 5 else 8 << 30)
