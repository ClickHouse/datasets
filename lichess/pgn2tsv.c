/* Lichess PGN to TSV, for the monthly standard-rated dumps.
 *
 *     zstd -dc lichess_db_standard_rated_2026-09.pgn.zst | pgn2tsv > month.tsv
 *
 * One row a game, twenty columns, in the order lichess_games declares them. Written in C
 * because the archive is 18 TB of text when it is unpacked: a Python parser runs at about
 * 30 MB/s and would need two months of wall clock, and this one runs at disk speed.
 *
 * The movetext is split into three parallel arrays rather than kept as the string it arrives
 * as. Nearly 70% of the bytes in a modern lichess game are the { [%clk 0:02:00] } annotation
 * repeated after every move, and as an array of integers that is both smaller and answerable:
 * you can ask how long somebody thought before blundering, which you cannot ask of a comment.
 *
 * It prints a count of games to stderr when it reaches the end of the input.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

#define MAXTAG   512
#define MAXMOVES 8192
#define MOVETEXT (4 << 20)

static char ev[MAXTAG], site[MAXTAG], white[MAXTAG], black[MAXTAG], result[MAXTAG];
static char utcdate[MAXTAG], utctime[MAXTAG], welo[MAXTAG], belo[MAXTAG];
static char wdiff[MAXTAG], bdiff[MAXTAG], eco[MAXTAG], opening[MAXTAG];
static char tc[MAXTAG], term[MAXTAG];
static char *mt; static size_t mtlen;

static char  *mv[MAXMOVES];     static int mvlen[MAXMOVES];
static int32_t clk[MAXMOVES];   static int nclk;
static int32_t evl[MAXMOVES];   static int nevl;
static int nmv;

static long long ngames;

static void reset(void) {
    ev[0]=site[0]=white[0]=black[0]=result[0]=utcdate[0]=utctime[0]=0;
    welo[0]=belo[0]=wdiff[0]=bdiff[0]=eco[0]=opening[0]=tc[0]=term[0]=0;
    mtlen = 0; nmv = nclk = nevl = 0;
}

/* A tag line is [Key "Value"]. Anything that is not exactly that shape is ignored. */
static void tag(char *s, size_t n) {
    char *key = s + 1, *sp = memchr(key, ' ', n - 1);
    if (!sp) return;
    *sp = 0;
    char *q1 = memchr(sp + 1, '"', n - (sp + 1 - s));
    if (!q1) return;
    char *q2 = s + n - 1;
    while (q2 > q1 && *q2 != '"') q2--;
    if (q2 <= q1) return;
    size_t len = q2 - q1 - 1;
    if (len >= MAXTAG) len = MAXTAG - 1;
    char *dst = NULL;
    switch (key[0]) {
    case 'E': if (!strcmp(key, "Event")) dst = ev; else if (!strcmp(key, "ECO")) dst = eco; break;
    case 'S': if (!strcmp(key, "Site")) dst = site; break;
    case 'W': if (!strcmp(key, "White")) dst = white;
              else if (!strcmp(key, "WhiteElo")) dst = welo;
              else if (!strcmp(key, "WhiteRatingDiff")) dst = wdiff; break;
    case 'B': if (!strcmp(key, "Black")) dst = black;
              else if (!strcmp(key, "BlackElo")) dst = belo;
              else if (!strcmp(key, "BlackRatingDiff")) dst = bdiff; break;
    case 'R': if (!strcmp(key, "Result")) dst = result; break;
    case 'U': if (!strcmp(key, "UTCDate")) dst = utcdate;
              else if (!strcmp(key, "UTCTime")) dst = utctime; break;
    case 'O': if (!strcmp(key, "Opening")) dst = opening; break;
    case 'T': if (!strcmp(key, "TimeControl")) dst = tc;
              else if (!strcmp(key, "Termination")) dst = term; break;
    }
    if (dst) { memcpy(dst, q1 + 1, len); dst[len] = 0; }
}

static int is_move_number(const char *t, int n) {
    int i = 0;
    while (i < n && t[i] >= '0' && t[i] <= '9') i++;
    if (i == 0) return 0;
    while (i < n && t[i] == '.') i++;
    return i == n;
}

static int is_result(const char *t, int n) {
    return (n == 3 && !memcmp(t, "1-0", 3)) || (n == 3 && !memcmp(t, "0-1", 3))
        || (n == 7 && !memcmp(t, "1/2-1/2", 7)) || (n == 1 && t[0] == '*');
}

/* Clocks arrive as H:MM:SS, and correspondence games run to days, so hours can exceed 24. */
static int32_t parse_clock(const char *p, const char *end) {
    long h = 0, m = 0, s = 0;
    char *q;
    h = strtol(p, &q, 10); if (q >= end || *q != ':') return -1;
    m = strtol(q + 1, &q, 10); if (q >= end || *q != ':') return -1;
    s = strtol(q + 1, &q, 10);
    return (int32_t)(h * 3600 + m * 60 + s);
}

/* An eval is a pawn score or a mate distance. Both land in one Int16 of centipawns: a score
 * is clamped to a hundred pawns, and a mate in n becomes 30000 - n with the winner's sign,
 * which keeps "mate is better than any score" true when you sort on it. */
static int32_t parse_eval(const char *p, const char *end) {
    int neg = 0;
    if (p < end && *p == '#') {
        p++;
        if (p < end && (*p == '-' || *p == '+')) { neg = (*p == '-'); p++; }
        long n = strtol(p, NULL, 10);
        if (n < 0) { n = -n; neg = 1; }
        if (n > 999) n = 999;
        long v = 30000 - n;
        return (int32_t)(neg ? -v : v);
    }
    double d = strtod(p, NULL);
    long cp = (long)(d * 100.0 + (d < 0 ? -0.5 : 0.5));
    if (cp > 10000) cp = 10000;
    if (cp < -10000) cp = -10000;
    return (int32_t)cp;
}

/* Walks the movetext once, collecting the SAN tokens and whatever the comments hold. */
static void split_moves(char *s, size_t n) {
    char *p = s, *end = s + n;
    while (p < end) {
        while (p < end && (*p == ' ' || *p == '\n' || *p == '\r' || *p == '\t')) p++;
        if (p >= end) break;
        if (*p == '{') {
            char *close = memchr(p, '}', end - p);
            if (!close) break;
            for (char *q = p; q < close - 6; q++) {
                if (q[0] != '[' || q[1] != '%') continue;
                if (!memcmp(q + 2, "clk ", 4)) {
                    int32_t v = parse_clock(q + 6, close);
                    if (v >= 0 && nclk < MAXMOVES) clk[nclk++] = v;
                } else if (!memcmp(q + 2, "eval ", 5)) {
                    if (nevl < MAXMOVES) evl[nevl++] = parse_eval(q + 7, close);
                }
            }
            p = close + 1;
            continue;
        }
        char *tok = p;
        while (p < end && *p != ' ' && *p != '\n' && *p != '\r' && *p != '\t') p++;
        int len = (int)(p - tok);
        if (len == 0) continue;
        if (is_move_number(tok, len) || is_result(tok, len) || tok[0] == '$') continue;
        /* Analysed games carry lichess's judgement on the move as a glyph: Nf3?!, Bd6??.
         * They are stripped, so that a move is one token however it was played; the eval
         * array says the same thing with a number. '+' and '#' are SAN and stay. */
        while (len > 1 && (tok[len-1] == '?' || tok[len-1] == '!')) len--;
        if (nmv < MAXMOVES) { mv[nmv] = tok; mvlen[nmv] = len; nmv++; }
    }
}

static void put_escaped(const char *s) {
    for (; *s; s++) {
        switch (*s) {
        case '\\': fputs("\\\\", stdout); break;
        case '\t': fputs("\\t", stdout); break;
        case '\n': fputs("\\n", stdout); break;
        case '\r': fputs("\\r", stdout); break;
        default: putchar_unlocked(*s);
        }
    }
}

static long num_or(const char *s, long dflt) {
    if (!s[0] || s[0] == '?') return dflt;
    char *e; long v = strtol(s, &e, 10);
    return e == s ? dflt : v;
}

static void emit(void) {
    if (!site[0] && !white[0]) return;

    /* The id is the last path component of the Site URL. */
    const char *id = strrchr(site, '/');
    id = id ? id + 1 : site;

    /* Event is one of
     *     Rated Blitz game
     *     Rated Blitz tournament https://lichess.org/tournament/GQG0tZn1
     *     Blitz swiss https://lichess.org/swiss/xxxxxxxx
     * Note the third: a swiss drops the "Rated" word even though the game is rated and the
     * file is the rated export, so the speed is found by looking for the word that says what
     * kind of event it was and taking the one before it, not by counting from the left. */
    int rated = strncmp(ev, "Casual", 6) != 0;
    char speed[64] = "";
    const char *kind = "", *tour = "";
    {
        const char *tok = ev, *prev = NULL;
        size_t prevlen = 0;
        while (*tok) {
            const char *sp = strchr(tok, ' ');
            size_t len = sp ? (size_t)(sp - tok) : strlen(tok);
            if ((len == 4 && !memcmp(tok, "game", 4))
             || (len == 10 && !memcmp(tok, "tournament", 10))
             || (len == 5 && !memcmp(tok, "swiss", 5))) {
                kind = (len == 4) ? "" : (len == 5 ? "swiss" : "arena");
                if (prev) {
                    size_t n = prevlen < sizeof speed ? prevlen : sizeof speed - 1;
                    memcpy(speed, prev, n); speed[n] = 0;
                }
                if (sp) { const char *slash = strrchr(sp, '/'); if (slash) tour = slash + 1; }
                break;
            }
            prev = tok; prevlen = len;
            if (!sp) break;
            tok = sp + 1;
        }
    }

    /* "600+8", or "-" for correspondence, where lichess states the pace in the Event instead. */
    long tci = 0, tcinc = 0;
    if (tc[0] && tc[0] != '-') {
        char *e; tci = strtol(tc, &e, 10);
        if (*e == '+') tcinc = strtol(e + 1, NULL, 10);
    }

    printf("%s\t", id);
    /* UTCDate is YYYY.MM.DD and ClickHouse wants dashes. */
    if (strlen(utcdate) == 10) printf("%.4s-%.2s-%.2s %s\t", utcdate, utcdate + 5, utcdate + 8,
                                      utctime[0] ? utctime : "00:00:00");
    else fputs("1970-01-01 00:00:00\t", stdout);
    printf("%s\t%d\t%s\t%s\t", speed, rated, kind, tour);
    put_escaped(white); putchar_unlocked('\t');
    put_escaped(black); putchar_unlocked('\t');
    printf("%s\t%ld\t%ld\t%ld\t%ld\t%s\t",
           result, num_or(welo, 0), num_or(belo, 0), num_or(wdiff, 0), num_or(bdiff, 0), eco);
    put_escaped(opening);
    printf("\t%ld\t%ld\t", tci, tcinc);
    put_escaped(term);

    fputs("\t[", stdout);
    for (int i = 0; i < nmv; i++) {
        if (i) putchar_unlocked(',');
        putchar_unlocked('\'');
        fwrite(mv[i], 1, mvlen[i], stdout);
        putchar_unlocked('\'');
    }
    fputs("]\t[", stdout);
    for (int i = 0; i < nclk; i++) { if (i) putchar_unlocked(','); printf("%d", clk[i]); }
    fputs("]\t[", stdout);
    for (int i = 0; i < nevl; i++) { if (i) putchar_unlocked(','); printf("%d", evl[i]); }
    fputs("]\n", stdout);
    ngames++;
}

int main(void) {
    static char line[MOVETEXT];
    mt = malloc(MOVETEXT);
    if (!mt) { fputs("out of memory\n", stderr); return 1; }
    setvbuf(stdout, malloc(1 << 22), _IOFBF, 1 << 22);
    reset();
    int in_game = 0;
    while (fgets(line, sizeof line, stdin)) {
        size_t n = strlen(line);
        while (n && (line[n-1] == '\n' || line[n-1] == '\r')) line[--n] = 0;
        if (n == 0) continue;
        if (line[0] == '[') {
            /* A tag line after movetext starts the next game. */
            if (in_game && mtlen) { split_moves(mt, mtlen); emit(); reset(); }
            in_game = 1;
            tag(line, n);
        } else {
            if (mtlen + n + 1 < MOVETEXT) {
                if (mtlen) mt[mtlen++] = ' ';
                memcpy(mt + mtlen, line, n);
                mtlen += n;
            }
        }
    }
    if (in_game && mtlen) { split_moves(mt, mtlen); emit(); }
    fflush(stdout);
    fprintf(stderr, "games=%lld\n", ngames);
    return 0;
}
