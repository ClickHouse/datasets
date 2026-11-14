#!/usr/bin/env python3
"""Decode one day of IEX TOPS from a gzipped pcap into TSV on stdout.

IEX publishes its market data as the raw multicast capture: a pcap of UDP packets, each carrying
an IEX-TP segment, each segment carrying a run of messages. Three layers to unwrap before there
is a quote in sight, and no library in the standard distribution does any of them - so this does,
in about two hundred lines, because the alternative is a dependency that has to be trusted with a
terabyte.

  parse.py <date> <feed> <pcap.gz> [--quotes]

Writes `trades` and `other` to two files named after the input, and a summary of message-type
counts to stderr. The counts are what the ledger records, which is how the monitor reconciles the
table against the file.

Quotes are counted and not written unless --quotes is given. There are about twenty-five of them
per trade and two hundred and seventy billion over the published history, which is more than this
collection is going to store; the count still goes in the ledger so that what was passed over is
recorded rather than forgotten. Skipping the formatting is also most of the speed: a day is 1.2 GB
of quote text against 50 MB of trades.

Layer 1, PCAP - and PCAPNG, because IEX changed format mid-history. The 2016 files are classic
libpcap (magic a1b2c3d4); by 2020 they are pcapng (magic 0a0d0d0a), which is a different
container entirely - a chain of typed blocks rather than a flat header and records. Both are
read here, picked by magic number, because a backfill that silently stopped working somewhere in
2017 would look exactly like a backfill that was still running.

Layer 2, IEX-TP. A 40-byte header per segment giving the message protocol, the session, and how
many messages follow. Segments are retransmitted during the day - the same stream offset arrives
more than once - so the offset is what deduplicates them; taking the packets at face value counts
some messages twice.

Layer 3, the messages. One byte of type, then a fixed layout per type. Prices are signed 64-bit
fixed point with four implied decimals; timestamps are nanoseconds since the Unix epoch. Symbols
are eight bytes, space-padded, and are NOT null-terminated.
"""
import gzip
import struct
import sys
from collections import Counter

PCAP_MAGICS = {
    0xA1B2C3D4: ("<", 1000),        # microseconds, little endian
    0xD4C3B2A1: (">", 1000),
    0xA1B23C4D: ("<", 1),           # nanoseconds
    0x4D3CB2A1: (">", 1),
}

# The TOPS message types, by their leading byte. The ones this turns into rows are Q and T; the
# rest are the day's structure - what was listed, what was halted, when the auctions ran - and
# they go to `other` rather than being dropped, because a trade at 09:30 means something
# different depending on whether the symbol was in an opening auction at the time.
TYPE_NAMES = {
    b"S": "system_event", b"D": "security_directory", b"H": "trading_status",
    b"O": "operational_halt", b"P": "short_sale_price_test", b"E": "security_event",
    b"Q": "quote_update", b"T": "trade_report", b"X": "official_price",
    b"B": "trade_break", b"A": "auction_information", b"I": "retail_liquidity_indicator",
}

PRICE_SCALE = 10000  # four implied decimals


def ts(ns):
    """Nanoseconds since the epoch -> 'YYYY-MM-DD HH:MM:SS.ffffff' plus the leftover nanos.

    ClickHouse DateTime64(9) takes the whole thing, but the string form has to carry all nine
    digits or the last three are silently lost - which at tick resolution is the difference
    between two events and one.
    """
    import datetime
    sec, rem = divmod(ns, 1_000_000_000)
    return datetime.datetime.fromtimestamp(sec, datetime.timezone.utc).strftime(
        "%Y-%m-%d %H:%M:%S") + ".%09d" % rem


def sym(b):
    return b.rstrip(b" ").decode("ascii", "replace")


PCAPNG_SHB = 0x0A0D0D0A
PCAPNG_EPB = 0x00000006
PCAPNG_SPB = 0x00000003


def udp_payload(frame):
    """The UDP payload of an Ethernet II frame, or None if it is not IPv4/UDP."""
    # IEX's capture has no VLAN tags; a handful of frames are ARP or IPv6 and are skipped.
    if len(frame) < 42 or frame[12:14] != b"\x08\x00":
        return None
    ihl = (frame[14] & 0x0F) * 4
    if frame[14 + 9] != 17:             # protocol is not UDP
        return None
    return frame[14 + ihl + 8:]


def packets_pcap(fh, endian):
    """Classic libpcap: a 24-byte file header, then 16-byte record headers and frames."""
    rec = struct.Struct(endian + "IIII")
    while True:
        hdr = fh.read(16)
        if len(hdr) < 16:
            return
        _, _, caplen, _ = rec.unpack(hdr)
        data = fh.read(caplen)
        if len(data) < caplen:
            return
        p = udp_payload(data)
        if p is not None:
            yield p


def packets_pcapng(fh, first):
    """pcapng: a chain of typed blocks, each carrying its own total length at both ends.

    Only Enhanced and Simple Packet Blocks hold frames; the rest describe the capture and are
    skipped by length. Endianness comes from the Section Header Block's byte-order magic, and a
    file may hold several sections, each with its own - so it is re-read rather than assumed.

    Every block must be consumed by its DECLARED length. The Section Header Block carries
    options, so it is not a fixed 28 bytes, and skipping a fixed amount desynchronises the walk
    and yields nothing at all rather than failing.
    """
    head12 = first + fh.read(8)          # block type, block length, byte-order magic
    if len(head12) < 12:
        return
    endian = "<" if head12[8:12] == b"\x4d\x3c\x2b\x1a" else ">"
    (blen,) = struct.unpack(endian + "I", head12[4:8])
    if blen < 12:
        return
    fh.read(blen - 12)                   # the rest of this block, trailing length included

    head = struct.Struct(endian + "II")
    epb = struct.Struct(endian + "IIIII")
    while True:
        hdr = fh.read(8)
        if len(hdr) < 8:
            return
        btype, blen = head.unpack(hdr)
        if blen < 12:
            return
        body = fh.read(blen - 12)
        if len(body) < blen - 12:
            return
        fh.read(4)                       # the trailing copy of the block length

        if btype == PCAPNG_SHB:
            if len(body) >= 4:
                endian = "<" if body[:4] == b"\x4d\x3c\x2b\x1a" else ">"
                head = struct.Struct(endian + "II")
                epb = struct.Struct(endian + "IIIII")
            continue
        if btype == PCAPNG_EPB:
            if len(body) < 20:
                continue
            _iface, _tshi, _tslo, caplen, _origlen = epb.unpack_from(body, 0)
            frame = body[20:20 + caplen]
        elif btype == PCAPNG_SPB:
            if len(body) < 4:
                continue
            frame = body[4:]
        else:
            continue
        p = udp_payload(frame)
        if p is not None:
            yield p


def packets(fh):
    """Yield the UDP payload of each packet, from either capture format."""
    head = fh.read(4)
    if len(head) < 4:
        return
    (magic_le,) = struct.unpack("<I", head)
    if magic_le == PCAPNG_SHB:
        yield from packets_pcapng(fh, head)
        return
    if magic_le in PCAP_MAGICS:
        endian, _ = PCAP_MAGICS[magic_le]
    else:
        (magic_be,) = struct.unpack(">I", head)
        if magic_be not in PCAP_MAGICS:
            raise SystemExit("not a pcap or pcapng: magic %08x" % magic_le)
        endian, _ = PCAP_MAGICS[magic_be]
    fh.read(20)                         # the rest of the 24-byte classic file header
    yield from packets_pcap(fh, endian)


def main():
    date, feed, path = sys.argv[1], sys.argv[2], sys.argv[3]
    want_quotes = "--quotes" in sys.argv[4:]
    base = path
    for suffix in (".gz", ".pcap"):
        if base.endswith(suffix):
            base = base[: -len(suffix)]

    counts = Counter()
    # The highest stream offset seen in each session, not every offset in the day.
    #
    # IEX-TP numbers a segment by the byte offset of its first message in the stream, so within
    # a session the offsets are strictly increasing and a retransmission is a segment whose
    # offset has already been passed. Keeping the whole set made this parser hold one Python
    # int per segment for a day: 35.8 GB resident on 2026-11-05, four of them at once under
    # IEX_JOBS=4, which is most of a 247 GB machine and took the background jobs of everything
    # else down with it. A session's high-water mark is one integer and answers the same
    # question.
    high_offset = {}
    dup_segments = 0
    opener = gzip.open if path.endswith(".gz") else open

    q_out = open(base + ".quotes.tsv", "w") if want_quotes else None
    t_out = open(base + ".trades.tsv", "w")
    o_out = open(base + ".other.tsv", "w")

    # IEX-TP header, exactly 40 bytes: version, reserved, protocol id, channel id, session id,
    # payload length, message count, stream offset, first sequence number, send time. Channel and
    # session are 4 bytes each, not 8 - getting that wrong makes the struct 44 bytes and every
    # packet too short to unpack.
    seg = struct.Struct("<BBHIIHHqqq")
    quote = struct.Struct("<BBq8sIqqI")  # Q: type flags ts symbol bidsize bidprice askprice asksize
    trade = struct.Struct("<BBq8sIqq")   # T: type flags ts symbol size price tradeid

    with opener(path, "rb") as raw:
        for payload in packets(raw):
            if len(payload) < 40:
                continue
            (_ver, _res, _proto, _chan, _sess, plen, mcount,
             offset, _first, _send) = seg.unpack_from(payload, 0)
            if mcount <= 0:
                continue
            # Retransmissions repeat a stream offset. Counting them twice would put the same
            # trade in the table twice.
            prev = high_offset.get(_sess)
            if prev is not None and offset <= prev:
                dup_segments += 1
                continue
            high_offset[_sess] = offset

            pos = 40
            end = min(len(payload), 40 + plen) if plen > 0 else len(payload)
            for _ in range(mcount):
                if pos + 2 > end:
                    break
                (mlen,) = struct.unpack_from("<H", payload, pos)
                pos += 2
                if mlen <= 0 or pos + mlen > end:
                    break
                body = payload[pos:pos + mlen]
                pos += mlen
                kind = body[:1]
                name = TYPE_NAMES.get(kind, "unknown")
                counts[name] += 1

                if kind == b"Q":
                    # Counted above; formatted only on request. See the module docstring.
                    if q_out is not None and mlen >= 42:
                        (_t, flags, when, s, bsz, bpx, apx, asz) = quote.unpack_from(body, 0)
                        q_out.write("%s\t%s\t%s\t%d\t%s\t%s\t%d\t%d\n" % (
                            date, ts(when), sym(s), bsz, bpx / PRICE_SCALE, apx / PRICE_SCALE,
                            asz, flags))
                elif kind == b"T" and mlen >= 38:
                    (_t, flags, when, s, size, px, tid) = trade.unpack_from(body, 0)
                    t_out.write("%s\t%s\t%s\t%d\t%s\t%d\t%d\n" % (
                        date, ts(when), sym(s), size, px / PRICE_SCALE, tid, flags))
                else:
                    # Everything else, kept as the raw bytes so that nothing is lost to a type
                    # this parser has not learned yet.
                    when = 0
                    s = ""
                    if mlen >= 18:
                        (when,) = struct.unpack_from("<q", body, 2)
                        s = sym(body[10:18])
                    o_out.write("%s\t%s\t%s\t%s\t%s\n" % (
                        date, ts(when) if when else "1970-01-01 00:00:00.000000000",
                        s, name, body.hex()))

    for f in (q_out, t_out, o_out):
        if f is not None:
            f.close()
    sys.stderr.write("date=%s feed=%s duplicate_segments=%d\n" % (date, feed, dup_segments))
    for name, n in sorted(counts.items(), key=lambda kv: -kv[1]):
        sys.stderr.write("  %-28s %d\n" % (name, n))
    sys.stderr.write("TOTALS quotes=%d trades=%d other=%d\n" % (
        counts["quote_update"], counts["trade_report"],
        sum(v for k, v in counts.items() if k not in ("quote_update", "trade_report"))))


if __name__ == "__main__":
    main()
