/* Host test of Units/cadunits.goc, see Tests/units.sh.
 * AUTHOR: OpenCode/Thomas Hass, AI-generated (Claude) */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
typedef unsigned short word;
typedef unsigned char byte;
typedef unsigned int dword;
typedef int sdword;
typedef dword WWFixedAsDWord;
typedef short Boolean;
typedef char TCHAR;
typedef struct { word DWF_frac; sdword DWF_int; } DWFixed;
typedef struct { DWFixed PDF_x; DWFixed PDF_y; } PointDWFixed;
#define _pascal
#define _far
#define TRUE ((Boolean) 0xffff)      /* as in geos.h, not 1 */
#define FALSE 0
/* The constant must have 32 bits, as with the target compiler */
#define MakeWWFixed(a) ((dword) ((a) * 65536L))
#include "cadunits.h"
#include "cadgeom.h"
#include "cadtool.h"
#include "cadpoint.h"
/* From CInclude/char.h */
#define C_QUOTEDBLLEFT 0xd2
#define C_QUOTEDBLRIGHT 0xd3
#define C_QUOTESNGLEFT 0xd4
#define C_QUOTESNGRIGHT 0xd5

typedef __int128 big;
static const long long unitNum[CUT_COUNT] = { 360, 3600, 360000, 72, 864, 72, 72 };
static const long long unitDen[CUT_COUNT] = { 127, 127, 127, 1, 1, 1, 1 };
static long long power[] = { 1, 10, 100, 1000, 10000 };
static long errors;

static long long get(DWFixed *p)
{
    return (long long) p->DWF_int * 65536 + p->DWF_frac;
}
static long long roundDiv(big a, big b)
{
    big q = ((a < 0 ? -a : a) * 2 + b) / (2 * b);
    return (long long) (a < 0 ? -q : q);
}
static dword rnd(void)
{
    static unsigned long long s = 12345;
    s = s * 6364136223846793005ULL + 1442695040888963407ULL;
    return (dword) (s >> 32);
}
static void text(sdword v, word dec, const char *want)
{
    char t[CAD_NUMBER_LENGTH];
    CadUnitsFormat(t, v, dec, '.');
    if (strcmp(t, want)) { errors++; printf("text %s, not %s\n", t, want); }
}

/* Reference for the assembler routine in Fast/fastManager.asm */
sdword CadMulDiv(sdword a, sdword b, sdword divisor)
{
    long long value;

    if (!divisor) return 0x7fffffff;
    value = roundDiv((big) a * b * (divisor < 0 ? -1 : 1), labs(divisor));
    return (value > 0x7fffffff || value < -0x7fffffffLL) ? 0x7fffffff : value;
}

/* Read a point. wantX, wantY: real distance from the origin in mm */
static CadUnits pu;
static PointDWFixed last;
static void point(const char *t, int sep, double wantX, double wantY)
{
    PointDWFixed p;
    double k = 72 / 25.4 * pu.CU_paper / pu.CU_real, x, y;

    if (!CadPointRead(&pu, t, sep, &last, &p)) {
        errors++; printf("%s refused\n", t); return;
    }
    x = (get(&p.PDF_x) - get(&pu.CU_origin.PDF_x)) / 65536.0;
    y = (get(&pu.CU_origin.PDF_y) - get(&p.PDF_y)) / 65536.0;
    if (fabs(x - wantX * k) > 2.0 / 65536 || fabs(y - wantY * k) > 2.0 / 65536)
        { errors++; printf("%s is %f %f, not %f %f\n", t, x, y, wantX * k,
                           wantY * k); }
}
static void refuse(const char *t, int sep)
{
    PointDWFixed p;
    if (CadPointRead(&pu, t, sep, &last, &p)) {
        errors++; printf("%s accepted\n", t);
    }
}
static void points(void)
{
    long i;
    char t[80];
    double worst = 0;

    pu.CU_unit = CUT_MILLIMETER; pu.CU_paper = 1; pu.CU_real = 1;
    pu.CU_origin.PDF_x.DWF_int = 20; pu.CU_origin.PDF_x.DWF_frac = 0x4000;
    pu.CU_origin.PDF_y.DWF_int = 842; pu.CU_origin.PDF_y.DWF_frac = 0;
    /* Last point: 72 points right and 144 points above the origin */
    last = pu.CU_origin;
    last.PDF_x.DWF_int += 72; last.PDF_y.DWF_int -= 144;

    point("5,27", '.', 5, 27); point("5;27", '.', 5, 27);
    point("5;27", ',', 5, 27); point("1,5;2,25", ',', 1.5, 2.25);
    point("-3.5,+.25", '.', -3.5, .25); point(" 5 ; 27 ", '.', 5, 27);
    point("5.;0", '.', 5, 0); point("0;0", '.', 0, 0);
    point("@", '.', 25.4, 50.8); point("@0;0", '.', 25.4, 50.8);
    point("@8;-4", '.', 33.4, 46.8); point("@10<90", '.', 25.4, 60.8);
    point("@10<0", '.', 35.4, 50.8); point("@10<180", '.', 15.4, 50.8);
    point("@10<-90", '.', 25.4, 40.8); point("@10<450", '.', 25.4, 60.8);
    point("@-10<0", '.', 15.4, 50.8); point("10<30", '.', 8.660254, 5);
    point("10<30,5", ',', 10 * cos(30.5 * M_PI / 180),
          10 * sin(30.5 * M_PI / 180));
    point("10<-3.25", '.', 10 * cos(3.25 * M_PI / 180),
          -10 * sin(3.25 * M_PI / 180));
    point("1in;2.5cm", '.', 25.4, 25); point("1IN;0.1M", '.', 25.4, 100);
    point("2\";10MM", '.', 50.8, 10); point("1'6\";1'6", '.', 457.2, 457.2);
    point("-1'-6.5\";1ft6in", '.', -469.9, 457.2);
    point("1\xd5" "6\xd3;1\xd4", '.', 457.2, 304.8);
    point("1ft;1'", '.', 304.8, 304.8);
    point("1.23456;0", '.', 1.2346, 0); point("1.23454999;0", '.', 1.2345, 0);
    pu.CU_unit = CUT_FOOT; pu.CU_real = 48;
    point("10;5'6", '.', 3048, 1676.4); point("@1;1", '.', 25.4 * 48 + 304.8,
                                              50.8 * 48 + 304.8);
    pu.CU_unit = CUT_METER; pu.CU_real = 100;
    point("3.81;250cm", '.', 3810, 2500); point("@5<36.87", '.',
        2540 + 5000 * cos(36.87 * M_PI / 180),
        5080 + 5000 * sin(36.87 * M_PI / 180));

    refuse("", '.'); refuse("5", '.'); refuse("5;", '.'); refuse(";5", '.');
    refuse("5,27", ','); refuse("1,2,3", ','); refuse("1.5;2", ',');
    refuse("5;27x", '.'); refuse("5;27;3", '.'); refuse("5<", '.');
    refuse("<5", '.'); refuse("@@5;5", '.'); refuse("5@5;5", '.');
    refuse("--5;5", '.'); refuse("5..5;5", '.'); refuse(".;.", '.');
    refuse("5km;5", '.'); refuse("5'6';1", '.'); refuse("5'6cm;1", '.');
    refuse("5<30cm", '.'); refuse("99999999999;0", '.'); refuse("-;5", '.');
    refuse("5'-;1", '.'); refuse("5-6;1", '.'); refuse("12' 6\"3;1", '.');
    refuse("1111111111111111111111;22222222222222222222", '.');

    point("5;27", 0, 5 * 1000, 27 * 1000); refuse("1.5;2", 0);

    /* Largest numbers: no overflow, the result is far outside */
    for (i = 0; i < 2; i++) {
        PointDWFixed p;
        pu.CU_unit = CUT_METER; pu.CU_paper = 10000; pu.CU_real = 1;
        if (!CadPointRead(&pu, i ? "-999999999;-999999999" :
                          "999999999;999999999", '.', &last, &p) ||
            labs(p.PDF_x.DWF_int) < 0x3ffff000 ||
            labs(p.PDF_y.DWF_int) < 0x3ffff000 ||
            (p.PDF_x.DWF_int < 0) != (i == 1) ||
            (p.PDF_y.DWF_int < 0) != (i == 0)) {
            errors++; printf("large number: %d %d\n", p.PDF_x.DWF_int,
                             p.PDF_y.DWF_int);
        }
    }

    /* Random angles, 5000 mm at 1:10 */
    pu.CU_unit = CUT_MILLIMETER; pu.CU_paper = 1; pu.CU_real = 10;
    for (i = 0; i < 1000000; i++) {
        PointDWFixed p;
        sdword a = rnd() % 3600000;
        double r = a * M_PI / 1800000, k = 72 / 25.4 / 10, e;
        sprintf(t, "%s5000<%d.%04d", (i & 1) ? "@" : "", a / 10000, a % 10000);
        if (!CadPointRead(&pu, t, '.', &last, &p)) { errors++; continue; }
        e = fabs(get(&p.PDF_x) / 65536.0 - ((i & 1) ? 72 : 0) - 20.25 -
                 5000 * k * cos(r));
        if (e > worst) worst = e;
        e = fabs(842 - ((i & 1) ? 144 : 0) - get(&p.PDF_y) / 65536.0 -
                 5000 * k * sin(r));
        if (e > worst) worst = e;
    }
    if (worst > 1.5 / 65536) errors++;
    printf("angles: largest error %.2f / 65536 point\n", worst * 65536);

    /* Random text must not crash, the sanitizer finds bad access */
    for (i = 0; i < 3000000; i++) {
        static const char set[] = "0123456789@<;,.-+'\"mcifnt \xd2\xd5";
        PointDWFixed p;
        int j, n = rnd() % 45;
        char *h = malloc(n + 1);
        for (j = 0; j < n; j++) h[j] = set[rnd() % (sizeof(set) - 1)];
        h[n] = 0;
        CadPointRead(&pu, h, ",."[i % 3], &last, &p);
        free(h);
    }
}

/* Read a number. want < 0: the function must refuse it, except angles */
static void number(const char *t, int sep, word type, sdword want, int ok)
{
    sdword v = 0;
    Boolean r = CadPointReadNumber(&pu, t, sep, type, &v);

    if (!r != !ok || (ok && v != want)) {
        errors++; printf("number %s: %d %d, not %d %d\n", t, !!r, v, ok, want);
    }
}
static void numbers(void)
{
    long i;
    double worst = 0;
    CadVector v;

    text(56, CUF_INCH + 4, "3 1/2\""); text(-56, CUF_INCH + 4, "-3 1/2\"");
    text(8, CUF_INCH + 4, "1/2\""); text(0, CUF_INCH + 4, "0\"");
    text(63 * 64 + 63, CUF_INCH + 6, "63 63/64\"");
    text(63 * 16 + 8, CUF_FOOT + 4, "5'-3 1/2\"");
    text(-60 * 8, CUF_FOOT + 3, "-5'-0\""); text(11, CUF_FOOT, "11\"");
    text(0x7fffffffL, CUF_FOOT + 6, "2796202'-7 63/64\"");

    pu.CU_unit = CUT_FOOT_INCH; pu.CU_paper = 1; pu.CU_real = 1;
    number("1/2", '.', CADF_LENGTH, 36L << 16, 1);
    number("3 1/2", '.', CADF_LENGTH, 252L << 16, 1);
    number("3-1/2\"", '.', CADF_LENGTH, 252L << 16, 1);
    number("-3 1/2", '.', CADF_LENGTH, -252L * 65536, 1);
    number("1'-3 1/2\"", '.', CADF_LENGTH, 1116L << 16, 1);
    number("-1'-3 1/2\"", '.', CADF_LENGTH, -1116L * 65536, 1);
    number("1'1/2", '.', CADF_LENGTH, 900L << 16, 1);
    number("1 1/2'", '.', CADF_LENGTH, 1296L << 16, 1);
    number("1/3", '.', CADF_LENGTH, 24L << 16, 1);
    number("1/2cm", '.', CADF_LENGTH, 928857, 1);
    number("1/0", '.', CADF_LENGTH, 0, 0); number("1/", '.', CADF_LENGTH, 0, 0);
    number("1/1001", '.', CADF_LENGTH, 0, 0);
    number("1.5/2", '.', CADF_LENGTH, 0, 0);
    number("3-4", '.', CADF_LENGTH, 0, 0); number("3-", '.', CADF_LENGTH, 0, 0);
    number("214748363 1/2", '.', CADF_LENGTH, 0, 0);

    /* Each text that the program writes can be read again */
    for (i = -40000; i < 40000; i++) {
        char t[CAD_NUMBER_LENGTH];
        word dec = ((i & 1) ? CUF_INCH : CUF_FOOT) + 6;
        CadUnitsFormat(t, i / 2, dec, ',');
        number(t, ',', CADF_SIZE, i / 2 * 73728, 1);
    }

    pu.CU_unit = CUT_INCH; pu.CU_paper = 1; pu.CU_real = 1;
    number("2", '.', CADF_LENGTH, 144L << 16, 1);
    number("-2", '.', CADF_LENGTH, -144L * 65536, 1);
    number("1ft", '.', CADF_LENGTH, 864L << 16, 1);
    number("0", '.', CADF_LENGTH, 0, 0);
    number("1000", '.', CADF_LENGTH, 0, 0);
    number("-1000", '.', CADF_LENGTH, 0, 0);
    number("2;3", '.', CADF_LENGTH, 0, 0); number("", '.', CADF_LENGTH, 0, 0);
    number("30", '.', CADF_ANGLE, 300000, 1);
    number("30,5", ',', CADF_ANGLE, 305000, 1);
    number("0", '.', CADF_ANGLE, 0, 1);
    number("-90", '.', CADF_ANGLE, 2700000, 1);
    number("450", '.', CADF_ANGLE, 900000, 1);
    number("30cm", '.', CADF_ANGLE, 0, 0);
    number("0.5", '.', CADF_FACTOR, 0x8000, 1);
    number("2", '.', CADF_FACTOR, 0x20000, 1);
    number("1,25", ',', CADF_FACTOR, 0x14000, 1);
    number("100", '.', CADF_FACTOR, 100L << 16, 1);
    number("100.1", '.', CADF_FACTOR, 0, 0);
    number("0", '.', CADF_FACTOR, 0, 0); number("0.001", '.', CADF_FACTOR, 0, 0);
    number("-1", '.', CADF_FACTOR, 0, 0); number("2x", '.', CADF_FACTOR, 0, 0);

    /* All angles. Y goes down */
    for (i = 0; i < 3600000; i++) {
        double a = i * M_PI / 1800000, e;
        CadPointGetDirection(i, &v);
        e = fabs(v.CV_x - cos(a) * CAD_UNIT_ONE);
        if (e > worst) worst = e;
        e = fabs(v.CV_y + sin(a) * CAD_UNIT_ONE);
        if (e > worst) worst = e;
    }
    printf("directions: largest error %.1f / 2^30\n", worst);
    if (worst > 16) errors++;
}

int main(void)
{
    CadUnits u;
    DWFixed p, back;
    PointDWFixed pt;
    long i, n = 0;
    sdword x, y;

    memset(&u, 0, sizeof(u));
    for (i = 0; i < 3000000; i++) {
        long long want, got;
        word dec = rnd() % 5;
        long long scale = power[dec];
        sdword r;
        u.CU_unit = rnd() % CUT_COUNT;
        u.CU_paper = (i & 1) ? 1 : 1 + rnd() % CAD_MAX_SCALE;
        u.CU_real = (i & 2) ? 1 : 1 + rnd() % CAD_MAX_SCALE;
        p.DWF_int = (sdword) rnd() >> (rnd() % 31);
        p.DWF_frac = rnd();
        if (p.DWF_int == -2147483647 - 1) continue;
        if (i % 3 == 0) {               /* a fraction of 1/1 to 1/64 */
            dec = rnd() % 7;
            scale = 1 << dec;
            dec += CUF_INCH;
        }
        want = roundDiv((big) get(&p) * unitDen[u.CU_unit] * u.CU_real *
                        scale, (big) unitNum[u.CU_unit] * u.CU_paper *
                        65536);
        if (want > 2147483647) want = 2147483647;
        if (want < -2147483647) want = -2147483647;
        got = CadUnitsToReal(&u, &p, dec);
        if (got != want && errors++ < 10)
            printf("toReal %lld, not %lld\n", got, want);

        r = (sdword) rnd() >> (rnd() % 31);
        if (r == -2147483647 - 1) continue;
        want = roundDiv((big) r * 65536 * unitNum[u.CU_unit] * u.CU_paper,
                        (big) unitDen[u.CU_unit] * u.CU_real * scale);
        CadUnitsToPaper(&u, r, dec, &back);
        if (want < 0x7fffffffLL * 65536 && want > -0x7fffffffLL * 65536) {
            got = get(&back);
            if (got != want && errors++ < 10)
                printf("toPaper %lld, not %lld\n", got, want);
            n++;
        }
    }
    for (i = 0; i < 1000000; i++) {
        long long want;
        dword zoom = rnd() >> (rnd() % 30) >> 1;
        p.DWF_int = (sdword) rnd() >> (rnd() % 31);
        p.DWF_frac = rnd();
        if (p.DWF_int == -2147483647 - 1) continue;
        want = (long long) ((big) get(&p) * zoom / 65536);
        if (want >= 0x7fffffffLL * 65536 || want <= -0x7fffffffLL * 65536)
            continue;
        CadUnitsZoom(&p, zoom, &back);
        if (get(&back) != want && errors++ < 10)
            printf("zoom %lld, not %lld\n", get(&back), want);
    }
    /* 297 mm = 841.89 points. A point 100 mm right and 50 mm above the
     * origin, scale 1:50, in m */
    u.CU_unit = CUT_METER; u.CU_paper = 1; u.CU_real = 50; u.CU_decimals = 3;
    u.CU_origin.PDF_x.DWF_int = 0; u.CU_origin.PDF_x.DWF_frac = 0;
    u.CU_origin.PDF_y.DWF_int = 842; u.CU_origin.PDF_y.DWF_frac = 0;
    CadUnitsToPaper(&u, 5000, 3, &pt.PDF_x);
    CadUnitsToPaper(&u, 42104 - 2500, 3, &pt.PDF_y);
    CadUnitsGetPosition(&u, &pt, &x, &y);
    if (x != 5000 || abs(y - (14852 - 39604)) > 1) {
        errors++; printf("position %d %d\n", x, y);
    }
    text(0, 0, "0"); text(0, 2, "0.00"); text(5, 2, "0.05");
    text(-1250, 2, "-12.50"); text(1234, 0, "1234"); text(100, 1, "10.0");
    text(-2147483647, 4, "-214748.3647"); text(7, 4, "0.0007");
    points();
    numbers();
    printf("%ld paper results in range, %ld errors\n", n, errors);
    return errors != 0;
}
