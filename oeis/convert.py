#!/usr/bin/env python3
"""Turn the OEIS git export into three TSV files: terms, sequences, keywords.

  convert.py <oeisdata.tar.gz> <out-prefix>

The source is 400,379 small files in a tarball, one per sequence, in the OEIS internal format -
a line-oriented thing where each line is `%X Annnnnn <content>` and X says what the content is.
Only five of the twenty-odd line types are needed here:

  %S %T %U  the terms, split across up to three lines purely because the format was designed for
            80-column terminals in 1973. They are concatenated.
  %N        the name, which is the sequence's definition
  %O        the offset: the index of the first term, and an OEIS-internal ranking number
  %K        the keywords
  %A        the author

The tarball is read as a STREAM. Extracting it first would be 400,379 inodes and several minutes
of filesystem; tarfile walks it in one pass.

Two value columns. Of 17.8 million terms, 2,006 do not fit in an Int256 - the longest is 285
digits. `value` is empty (NULL) for those and `value_str` always carries the exact digits. The
test is by VALUE, not by digit count: Int256 holds every 76-digit number and only some 77-digit
ones, so counting digits would wrongly reject about a thousand terms that fit perfectly well.
"""
import re
import sys
import tarfile

INT256_LO = -(2 ** 255)
INT256_HI = 2 ** 255 - 1

LINE = re.compile(rb"^%([A-Za-z]) A(\d{6})(?: (.*))?$")


def esc(s):
    return s.replace("\\", "\\\\").replace("\t", " ").replace("\n", " ").replace("\r", "")


def main():
    tar_path, prefix = sys.argv[1], sys.argv[2]
    terms_out = open(prefix + ".terms.tsv", "w")
    seqs_out = open(prefix + ".sequences.tsv", "w")
    kw_out = open(prefix + ".keywords.tsv", "w")

    n_seq = n_terms = n_kw = n_big = 0
    skipped_no_terms = 0

    with tarfile.open(tar_path, "r|gz") as tar:
        for member in tar:
            if not member.isfile() or not member.name.endswith(".seq"):
                continue
            fh = tar.extractfile(member)
            if fh is None:
                continue

            a_number = None
            digits = []
            name = offset = keywords = author = None
            for raw in fh:
                m = LINE.match(raw.rstrip(b"\r\n"))
                if not m:
                    continue
                tag, num, content = m.group(1), m.group(2), (m.group(3) or b"")
                if a_number is None:
                    a_number = int(num)
                if tag in (b"S", b"T", b"U"):
                    digits.append(content.decode("utf8", "replace"))
                elif tag == b"N" and name is None:
                    name = content.decode("utf8", "replace")
                elif tag == b"O" and offset is None:
                    offset = content.decode("utf8", "replace")
                elif tag == b"K" and keywords is None:
                    keywords = content.decode("utf8", "replace")
                elif tag == b"A" and author is None:
                    author = content.decode("utf8", "replace")

            if a_number is None:
                continue

            # The offset line is "first,second"; a few entries have only the first, and a very
            # few have none at all. OEIS's own default is 1.
            off1, off2 = 1, 1
            if offset:
                parts = offset.split(",")
                try:
                    off1 = int(parts[0].strip())
                    if len(parts) > 1:
                        off2 = int(parts[1].strip())
                except ValueError:
                    pass

            text = "".join(digits).strip().strip(",")
            values = [t for t in text.split(",") if t] if text else []
            if not values:
                # Entries with no terms at all: recently allocated A-numbers, and the handful
                # that were withdrawn. They still get a row in `sequences` - the name is the
                # interesting part - but contribute nothing to `terms`.
                skipped_no_terms += 1

            for i, t in enumerate(values):
                try:
                    v = int(t)
                except ValueError:
                    continue
                n_terms += 1
                if INT256_LO <= v <= INT256_HI:
                    fits = t
                else:
                    fits = "\\N"
                    n_big += 1
                terms_out.write("%d\t%d\t%s\t%s\n" % (a_number, off1 + i, fits, t))

            seqs_out.write("%d\t%s\t%d\t%d\t%d\t%s\n" % (
                a_number, esc(name or ""), off1, off2, len(values), esc(author or "")))
            n_seq += 1

            for k in (keywords or "").split(","):
                k = k.strip()
                if k:
                    kw_out.write("%s\t%d\n" % (esc(k), a_number))
                    n_kw += 1

    for f in (terms_out, seqs_out, kw_out):
        f.close()
    # One key per line, anchored. All on one line, a greedy `.*terms=` in the shell matches
    # `without_terms=` instead and the loader decides it parsed nothing.
    for k, v in (("sequences", n_seq), ("terms", n_terms), ("keywords", n_kw),
                 ("too_big_for_int256", n_big), ("sequences_without_terms", skipped_no_terms)):
        sys.stderr.write("%s=%d\n" % (k, v))


if __name__ == "__main__":
    main()
