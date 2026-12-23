# unpack.py <shard.zip>: all of its CSV members as one CSV on stdout, with the segment id (the name of the
# member) as the first column. "<segments> <rows>" goes to stderr. zipfile checks the CRC of every member.
# clickhouse local reads such archives itself, but at 76,000 members a shard it opens a pipeline for
# each: 33 seconds for five H01 shards, against 4 this way (2026-12-22).
import sys, zipfile

segments = rows = 0
with zipfile.ZipFile(sys.argv[1]) as archive:
    for member in archive.infolist():
        data = archive.read(member)
        if not data:
            continue
        if not data.endswith(b'\n'):
            data += b'\n'
        prefix = str(int(member.filename.removesuffix('.csv'))).encode() + b','
        sys.stdout.buffer.write(prefix + data[:-1].replace(b'\n', b'\n' + prefix) + b'\n')
        segments += 1
        rows += data.count(b'\n')
sys.stdout.buffer.flush()
print(segments, rows, file=sys.stderr)
