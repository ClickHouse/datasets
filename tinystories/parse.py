#!/usr/bin/env python3
"""Turn the TinyStories archives into JSONEachRow on stdout.

    parse.py all <TinyStories_all_data.tar.gz>        -> rows for `tinystories`
    parse.py v2  <split> <TinyStoriesV2-...txt>       -> rows for `tinystories_v2`

JSONEachRow rather than TSV because `words` and `features` are arrays: ClickHouse does not
TSV-unescape an array field before parsing it, so a value holding a quote has to be escaped
exactly once, for the literal and not for the line. JSON has no such seam.

The `all_data` archive is forty-odd JSON files, each a complete JSON array of story objects.
They are read one file at a time out of the tar stream and parsed whole - a shard is about
35 MB, so this costs tens of megabytes rather than the gigabyte-and-a-half of the archive -
and in sorted name order, which is what makes the assigned ids reproducible.
"""
import json
import sys
import tarfile


def emit(row, out):
    out.write(json.dumps(row, ensure_ascii=False) + '\n')


def parse_all(path, out):
    n = 0
    with tarfile.open(path, 'r:gz') as tar:
        # Sorted, so the ids do not depend on the order the archive happens to store members in.
        members = sorted((m for m in tar.getmembers()
                          if m.isfile() and m.name.endswith('.json')),
                         key=lambda m: m.name)
        for m in members:
            f = tar.extractfile(m)
            if f is None:
                continue
            shard = m.name.rsplit('/', 1)[-1]
            for rec in json.load(f):
                inst = rec.get('instruction') or {}
                emit({
                    'id': n,
                    'shard': shard,
                    'story': (rec.get('story') or '').strip(),
                    'summary': (rec.get('summary') or '').strip(),
                    'source': rec.get('source') or '',
                    'words': [w for w in (inst.get('words') or []) if w],
                    'features': [x for x in (inst.get('features') or []) if x],
                    # "prompt:" with the colon inside the key is how the source spells it. Accept
                    # the sane spelling too, in case it is ever corrected upstream.
                    'prompt': (inst.get('prompt:') or inst.get('prompt') or '').strip(),
                }, out)
                n += 1
    return n


def parse_v2(split, path, out):
    """Stories separated by a line holding only <|endoftext|>."""
    n = 0
    buf = []
    with open(path, encoding='utf-8', errors='replace') as f:
        for line in f:
            if line.strip() == '<|endoftext|>':
                story = ''.join(buf).strip()
                buf = []
                if story:
                    emit({'split': split, 'id': n, 'story': story}, out)
                    n += 1
            else:
                buf.append(line)
    story = ''.join(buf).strip()
    if story:
        emit({'split': split, 'id': n, 'story': story}, out)
        n += 1
    return n


def main():
    out = sys.stdout
    if sys.argv[1] == 'all':
        n = parse_all(sys.argv[2], out)
    elif sys.argv[1] == 'v2':
        n = parse_v2(sys.argv[2], sys.argv[3], out)
    else:
        sys.exit('usage: parse.py all <tar.gz> | parse.py v2 <split> <txt>')
    sys.stderr.write(f'stories={n}\n')


if __name__ == '__main__':
    main()
