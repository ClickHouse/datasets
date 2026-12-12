#!/usr/bin/env python3
"""One day of a parliament's record, from TheyWorkForYou's XML to TSV.

    convert.py <chamber> <date> <version letter> < debates2015-05-27b.xml

The XML is flat rather than nested: headings and speeches are siblings, and a speech belongs
to whichever headings most recently preceded it. So the parse carries the current major and
minor heading forward as it walks, which is also how a reader of Hansard knows what is being
debated.

    <major-heading>  MESSAGE TO ATTEND HER MAJESTY
    <minor-heading>  Members Sworn
    <speech id="..." speakername="Mr Speaker" person_id=".../10040" colnum="29" time="14:30:00">
        <p>...</p><p>...</p>

A speech with no speakername is the clerk's narration - "The Speaker suspended the sitting" -
and is kept, because the proceedings are not only the speaking.

Every file declares its own HTML entities in an internal DTD subset, which ElementTree reads,
so no special parser is needed.

Prints `speeches=... bytes=...` to stderr.
"""
import re, sys
import xml.etree.ElementTree as ET


def esc(s):
    return (s.replace('\\', '\\\\').replace('\t', '\\t')
             .replace('\n', '\\n').replace('\r', '\\r'))


def text_of(el):
    """All the text under an element, with the inline markup dropped and spacing kept."""
    parts = []
    for node in el.iter():
        if node.text:
            parts.append(node.text)
        if node is not el and node.tail:
            parts.append(node.tail)
    return re.sub(r'[ \t]+', ' ', ''.join(parts)).strip()


def main(chamber, date, version):
    try:
        root = ET.parse(sys.stdin.buffer).getroot()
    except ET.ParseError as e:
        print('parse error: %s' % e, file=sys.stderr)
        return 1
    # A superseded version is a file of nothing but redirects to the version that replaced it.
    if root.get('latest') == 'no':
        print('speeches=0 bytes=0 superseded=1', file=sys.stderr)
        return 0

    major = minor = ''
    n = nbytes = seq = 0
    out = sys.stdout
    for el in root:
        tag = el.tag
        if tag == 'major-heading':
            major = text_of(el); minor = ''
            continue
        if tag == 'minor-heading':
            minor = text_of(el)
            continue
        if tag not in ('speech', 'question', 'reply', 'ques', 'reply-text'):
            continue
        body = ' '.join(text_of(p) for p in el.findall('p')) or text_of(el)
        if not body:
            continue
        seq += 1
        # person_id is uk.org.publicwhip/person/10040, and only the number is worth keeping.
        # It is also literally "unknown" where TheyWorkForYou could not match the speaker to a
        # member, which is a third of some early days; that becomes 0.
        pid = (el.get('person_id') or '').rsplit('/', 1)[-1]
        pid = pid if pid.isdigit() else '0'
        out.write('\t'.join([
            esc(el.get('id') or ''), chamber, date, version, str(seq),
            esc(el.get('speakername') or ''), pid,
            esc(major), esc(minor),
            esc(el.get('time') or ''), esc(el.get('colnum') or ''),
            esc(body),
        ]) + '\n')
        n += 1
        nbytes += len(body)
    out.flush()
    print('speeches=%d bytes=%d' % (n, nbytes), file=sys.stderr)
    return 0


if __name__ == '__main__':
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2], sys.argv[3]))
