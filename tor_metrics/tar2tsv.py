"""Turn a tar stream on stdin into TSV on stdout: one line per regular file, <path>\t<content>.

Both fields are escaped the way ClickHouse's TabSeparated reads them back (backslash, tab, newline,
carriage return, NUL), so a descriptor file becomes exactly one String value with its bytes intact.

Why this exists rather than `file('<archive> :: <glob>', RawBLOB)`: ClickHouse's archive reader
costs about 100 microseconds per member, which is nothing for a month of consensuses (740 files of
3.5 MB) and most of the time for a month of server descriptors (165,000-511,000 files of 2-3 KB):
17 seconds to read 2008-03 against 4 for `xz -dc` alone. Python's tarfile in stream mode keeps up
with xz, and TSV on stdin is parsed by ClickHouse in parallel.

With --server-descriptors, a line is one complete descriptor instead of one file (see
descriptors() below), and stderr also says how many descriptors were sent and how many incomplete
pieces were dropped.

Usage: xz -dc archive.tar.xz | python3 -I tar2tsv.py [--server-descriptors]
"""
import re
import sys
import tarfile

# A server descriptor runs from a line "router ..." through its signature block. Nothing else in a
# descriptor starts a line with "router " ("router-signature" and "router-sig-ed25519" have a hyphen).
ROUTER = re.compile(rb"^router ", re.M)
SIGNATURE = re.compile(rb"\nrouter-signature\n-----BEGIN SIGNATURE-----\n[A-Za-z0-9+/=\n]*?-----END SIGNATURE-----\n")


def descriptors(data):
    """The complete descriptors in one file, and the number of incomplete pieces in it.

    The file is cut at every line that starts with "router "; a piece is a descriptor if it holds a
    signature block, and the descriptor ends with that block. What follows the block is dropped:
    CollecTor's annotations ("@type server-descriptor 1.0" of the next descriptor, "@downloaded-at"
    since 2026-04). A piece with no signature block is a descriptor cut off by the source, and is
    dropped and counted; so is a file with no "router " line at all. Measured cases:
      - 2016-09: 193 of 612,066 files hold the head of a descriptor cut at an arbitrary byte, then
        a complete one ("bandwidth 10023553@uploaded-at ...").
      - 2026-04: one file of 2,005,764,222 bytes holds 320,881 descriptors one after another (20
        of them cut off), and 65 files end inside their descriptor.
    """
    starts = [m.start() for m in ROUTER.finditer(data)]
    if not starts:
        return [], 1
    out, incomplete = [], 0
    for i, s in enumerate(starts):
        piece = data[s:starts[i + 1] if i + 1 < len(starts) else len(data)]
        m = SIGNATURE.search(piece)
        if m:
            out.append(piece[:m.end()])
        else:
            incomplete += 1
    return out, incomplete


def esc(b):
    return (b.replace(b"\\", b"\\\\").replace(b"\t", b"\\t").replace(b"\n", b"\\n")
             .replace(b"\r", b"\\r").replace(b"\0", b"\\0"))


def main():
    out = sys.stdout.buffer
    split = sys.argv[1:] == ["--server-descriptors"]
    if sys.argv[1:] and not split:
        sys.exit("usage: tar2tsv.py [--server-descriptors]")
    n = empty = sent = incomplete = 0
    with tarfile.open(fileobj=sys.stdin.buffer, mode="r|") as tar:
        for m in tar:
            if not m.isfile():
                continue
            # A zero-byte member holds no descriptor: server-descriptors-2015-11 has 32 of them
            # among 827,997 files, and parsing one fails on its missing router line. Skipped and
            # counted, so the caller can bound them; the last line stays the count of files sent.
            if m.size == 0:
                empty += 1
                continue
            f = tar.extractfile(m)
            data = f.read()
            if len(data) != m.size:
                sys.exit("%s: read %d of %d bytes" % (m.name, len(data), m.size))
            name = esc(m.name.encode("utf-8", "surrogateescape"))
            if split:
                ds, bad = descriptors(data)
                incomplete += bad
            else:
                ds = [data]
            for d in ds:
                out.write(name)
                out.write(b"\t")
                out.write(esc(d))
                out.write(b"\n")
            sent += len(ds)
            n += 1
    out.flush()
    # The empty members skipped, then the count of members sent, for the caller to check against
    # what it staged. The count must stay the last line.
    if split:
        print("descriptors %d" % sent, file=sys.stderr)
        print("incomplete %d" % incomplete, file=sys.stderr)
    print("empty %d" % empty, file=sys.stderr)
    print(n, file=sys.stderr)


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        # The reader (clickhouse-local) went away, which means it failed and has said why; a
        # traceback here only buries its message. Still a failure for the pipeline.
        sys.stderr.write("tar2tsv.py: output closed by the reader\n")
        sys.exit(1)
