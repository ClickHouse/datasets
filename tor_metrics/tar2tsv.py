"""Turn a tar stream on stdin into TSV on stdout: one line per regular file, <path>\t<content>.

Both fields are escaped the way ClickHouse's TabSeparated reads them back (backslash, tab, newline,
carriage return, NUL), so a descriptor file becomes exactly one String value with its bytes intact.

Why this exists rather than `file('<archive> :: <glob>', RawBLOB)`: ClickHouse's archive reader
costs about 100 microseconds per member, which is nothing for a month of consensuses (740 files of
3.5 MB) and most of the time for a month of server descriptors (165,000-511,000 files of 2-3 KB):
17 seconds to read 2008-03 against 4 for `xz -dc` alone. Python's tarfile in stream mode keeps up
with xz, and TSV on stdin is parsed by ClickHouse in parallel.

Usage: xz -dc archive.tar.xz | python3 -I tar2tsv.py
"""
import sys
import tarfile


def esc(b):
    return (b.replace(b"\\", b"\\\\").replace(b"\t", b"\\t").replace(b"\n", b"\\n")
             .replace(b"\r", b"\\r").replace(b"\0", b"\\0"))


def main():
    out = sys.stdout.buffer
    n = empty = 0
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
            out.write(esc(m.name.encode("utf-8", "surrogateescape")))
            out.write(b"\t")
            out.write(esc(data))
            out.write(b"\n")
            n += 1
    out.flush()
    # The empty members skipped, then the count of members sent, for the caller to check against
    # what it staged. The count must stay the last line.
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
