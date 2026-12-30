/*
 * W32PROBE.EXE - what does this Tseng ET4000/W32 card offer a PC/GEOS
 * video driver?
 *
 * A bring-up tool for the PC/GEOS W32 accelerated drivers, the counterpart
 * of S3PROBE and ATIPROBE.  It does, in this order:
 *
 *   1. The chip: an ET4000 has a writable CRTC 33h, a W32 a writable
 *      segment register 3CBh; the IMA port 217Ah index ECh gives the W32
 *      type in bits 7-4 (et4_driver.c of XFree86 3.3.6), index EFh the
 *      bus.  CRTC 37h gives the memory configuration.
 *   2. The VESA BIOS: version, memory and every mode with its size, depth
 *      and window.
 *   3. In the given mode: open the memory-mapped engine registers (CRTC
 *      36h bit 3: MMU apertures at B8000-BDFFF, registers at BFF00 while
 *      the window is 64K at A0000), prepare the engine as tseng_init_acl
 *      does, then fill and copy in the four directions with it, read the
 *      pixels back through the VESA window and compare them; on a W32p
 *      also draw lines; at last time the engine against the CPU.
 *
 * Steps 1-2 change nothing but the probe registers, which are put back.
 * Step 3 ends in text mode.  Everything goes to W32PROBE.TXT and to the
 * screen.
 *
 * Usage:  W32PROBE [mode] [/L]
 *         mode  VESA mode in hex, 8, 15 or 16 bits per pixel (default 101)
 *         /L    list only, no engine test
 *
 * Build (Open Watcom, 16 bit):
 *   wcl -ms -bt=dos -os -3 -fe=w32probe.exe w32probe.c
 */

#include <dos.h>
#include <conio.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef unsigned char  byte;
typedef unsigned short word;
typedef unsigned long  dword;

/* engine registers at BFF0:0000 (tseng_acl.c offsets) */
#define MMU_BASE0     0x00
#define MMU_BASE1     0x04
#define MMU_BASE2     0x08
#define MMU_CONTROL   0x13
#define ACL_SUSPEND   0x30
#define ACL_OSR       0x31
#define ACL_SYNC      0x32
#define ACL_INT_MASK  0x34
#define ACL_INT_STAT  0x35
#define ACL_STATUS    0x36
#define ACL_NQ_X      0x38
#define ACL_NQ_Y      0x3A
#define ACL_PAT_ADDR  0x80
#define ACL_SRC_ADDR  0x84
#define ACL_PAT_YOFF  0x88
#define ACL_SRC_YOFF  0x8A
#define ACL_DST_YOFF  0x8C
#define ACL_VBS       0x8E      /* W32, W32i: virtual bus size */
#define ACL_PIX_DEPTH 0x8E      /* W32p: pixel depth */
#define ACL_XY_DIR    0x8F
#define ACL_PAT_WRAP  0x90
#define ACL_SRC_WRAP  0x92
#define ACL_X_POS     0x94
#define ACL_Y_POS     0x96
#define ACL_X_COUNT   0x98
#define ACL_Y_COUNT   0x9A
#define ACL_ROUTING   0x9C
#define ACL_RELOAD    0x9D
#define ACL_BG_ROP    0x9E
#define ACL_FG_ROP    0x9F
#define ACL_DST_ADDR  0xA0
#define ACL_MIX_ADDR  0xA4
#define ACL_MIX_YOFF  0xA8
#define ACL_ERR_TERM  0xAA
#define ACL_DMINOR    0xAC
#define ACL_DMAJOR    0xAE

#define REGSEG  0xBFF0
#define MMUSEG  0xB800          /* aperture 0: the scratch colours */

static volatile byte far *acl = (volatile byte far *) MK_FP(REGSEG, 0);

static void w8(word r, byte v)   { acl[r] = v; }
static void w16(word r, word v)  { *(volatile word far *) (acl + r) = v; }
static void w32(word r, dword v)
{
    /* low word first: the high byte of the destination address starts */
    *(volatile word far *) (acl + r) = (word) v;
    *(volatile word far *) (acl + r + 2) = (word) (v >> 16);
}
static byte r8(word r)           { return acl[r]; }
static dword r32(word r)
{
    return *(volatile word far *) (acl + r) |
           ((dword) *(volatile word far *) (acl + r + 2) << 16);
}

static FILE *logf;
static byte  vbeinfo[512];

#pragma pack(1)
typedef struct {
    word  attr;     byte winA, winB;  word gran, size, segA, segB;
    dword func;     word bpl, xres, yres;
    byte  cw, ch, planes, bpp, banks, model, bsize, pages, res;
    byte  rmask, rpos, gmask, gpos, bmask, bpos, xmask, xpos, dcm;
    dword lfb;
    byte  pad[216];
} ModeInfo;
#pragma pack()

static ModeInfo mi, tm;
static char  out[12288];
static int   outlen;

static void say(const char *fmt, ...)
{
    va_list ap;
    char line[256];
    va_start(ap, fmt); vsprintf(line, fmt, ap); va_end(ap);
    if (logf) { fputs(line, logf); fflush(logf); }
    if (outlen + strlen(line) < sizeof(out) - 1) {
        strcpy(out + outlen, line);
        outlen += strlen(line);
    }
}

static word vbe_call(word ax, word bx, word cx, void far *buf)
{
    union REGS r; struct SREGS s;
    segread(&s);
    r.x.ax = ax; r.x.bx = bx; r.x.cx = cx;
    r.x.di = FP_OFF(buf); s.es = FP_SEG(buf);
    int86x(0x10, &r, &r, &s);
    return r.x.ax;
}

/* ---- chip --------------------------------------------------------------- */

static word crtc;                       /* 3D4h or 3B4h */
static int  w32type = -1;               /* bits 7-4 of IMA ECh, -1: no W32 */
static int  is_w32p;                    /* W32p register layout (rev B+) */

static byte crtc_rd(byte i)      { outp(crtc, i); return inp(crtc + 1); }
static void crtc_wr(byte i, byte v) { outp(crtc, i); outp(crtc + 1, v); }

static const char *typename(int t)
{
    switch (t) {
    case 0:  return "ET4000/W32";
    case 1:  return "ET4000/W32i rev a";
    case 3:  return "ET4000/W32i rev b";
    case 11: return "ET4000/W32i rev c";
    case 2:  return "ET4000/W32p rev a";
    case 5:  return "ET4000/W32p rev b";
    case 6:  return "ET4000/W32p rev d";
    case 7:  return "ET4000/W32p rev c";
    }
    return "unknown W32";
}

static void unlock(void)
{
    outp(0x3BF, 0x03);                  /* the ET4000 "key" */
    outp(crtc == 0x3D4 ? 0x3D8 : 0x3B8, 0xA0);
}

static int probe_chip(void)
{
    byte o, n;
    crtc = (inp(0x3CC) & 1) ? 0x3D4 : 0x3B4;
    unlock();
    o = crtc_rd(0x33);
    crtc_wr(0x33, o ^ 0x0F); n = crtc_rd(0x33); crtc_wr(0x33, o);
    if (n != (byte) (o ^ 0x0F)) {
        say("chip     no ET4000 (CRTC 33h not writable)\n");
        return 0;
    }
    o = inp(0x3CB);
    outp(0x3CB, 0x33); n = inp(0x3CB); outp(0x3CB, o);
    if (n != 0x33) {
        say("chip     ET4000, no W32 (3CBh not writable)\n");
        return 0;
    }
    outp(0x217A, 0xEC); w32type = inp(0x217B) >> 4;
    /* the W32p layout: W32p rev b, c, d (rev a is treated as a W32i
       here, as 86Box does) */
    is_w32p = (w32type == 5 || w32type == 6 || w32type == 7);
    outp(0x217A, 0xEF); n = inp(0x217B);
    say("chip     %s (IMA ECh type %d), IMA EFh %02X, CRTC 32h %02X, "
        "36h %02X, 37h %02X\n", typename(w32type), w32type, n,
        crtc_rd(0x32), crtc_rd(0x36), crtc_rd(0x37));
    return 1;
}

/* ---- VESA ----------------------------------------------------------------- */

static void list_modes(void)
{
    word far *mp = *(word far * far *) (vbeinfo + 14);
    int n = 0;
    say("vesa     version %X.%X, %u KiB, OEM \"%Fs\"\n", vbeinfo[5], vbeinfo[4],
        *(word *) (vbeinfo + 18) * 64, *(char far * far *) (vbeinfo + 6));
    for (; *mp != 0xFFFF && n < 120; mp++, n++) {
        word m = *mp;
        memset(&mi, 0, sizeof mi);
        if (vbe_call(0x4F01, 0, m, &mi) != 0x004F) {
            say("  %03X  no info\n", m);
            continue;
        }
        if (!(mi.attr & 0x10)) continue;        /* text mode */
        say("  %03X  %4ux%-4u %2u bpp  %4u B/line  attr %04X  win %uK gran %uK"
            " A=%04X/%02X B=%04X/%02X%s", m, mi.xres, mi.yres, mi.bpp, mi.bpl,
            mi.attr, mi.size, mi.gran, mi.segA, mi.winA, mi.segB, mi.winB,
            (mi.attr & 1) ? "" : "  (not supported)");
        if (mi.bpp == 16 || mi.bpp == 15)
            say("  %u:%u:%u", mi.rmask, mi.gmask, mi.bmask);
        say("\n");
    }
}

/* ---- pixels through the VESA window ---------------------------------------- */

static word cur_bank = 0xFFFF, gran_shift, winseg = 0xA000;
static word pitch, bypp = 1, xres, yres;
static dword vram, scratch;
static dword timeouts;

static void set_bank(word b)
{
    union REGS r;
    if (b == cur_bank) return;
    cur_bank = b;
    r.x.ax = 0x4F05; r.x.bx = 0; r.x.dx = b << gran_shift;
    int86(0x10, &r, &r);
    r.x.ax = 0x4F05; r.x.bx = 1; r.x.dx = b << gran_shift;
    int86(0x10, &r, &r);
}

static byte far *pix(word x, word y)
{
    dword o = (dword) y * pitch + (dword) x * bypp;
    set_bank((word) (o >> 16));
    return (byte far *) MK_FP(winseg, (word) o);
}

static word get_px(word x, word y)
{
    byte far *p = pix(x, y);
    return bypp == 2 ? *(word far *) p : *p;
}

static void put_px(word x, word y, word c)
{
    byte far *p = pix(x, y);
    if (bypp == 2) *(word far *) p = c; else *p = (byte) c;
}

static byte line_buf[4096];

static void line_io(word x, word y, word w, byte *buf, int to_vram)
{
    dword o = (dword) y * pitch + (dword) x * bypp;
    w *= bypp;
    while (w) {
        word off = (word) o, run = w;
        if ((dword) off + run > 0x10000UL) run = (word) (0x10000UL - off);
        set_bank((word) (o >> 16));
        if (to_vram) _fmemcpy(MK_FP(winseg, off), (byte far *) buf, run);
        else         _fmemcpy((byte far *) buf, MK_FP(winseg, off), run);
        o += run; w -= run; buf += run;
    }
}

static void cpu_fill(word x, word y, word w, word h, word c)
{
    for (; h; h--, y++) {
        dword o = (dword) y * pitch + (dword) x * bypp;
        word  n = w * bypp;
        while (n) {
            word off = (word) o, run = n;
            if ((dword) off + run > 0x10000UL) run = (word) (0x10000UL - off);
            set_bank((word) (o >> 16));
            if (bypp == 1) _fmemset(MK_FP(winseg, off), (byte) c, run);
            else {
                word far *q = (word far *) MK_FP(winseg, off);
                word k;
                for (k = run / 2; k; k--) *q++ = c;
            }
            o += run; n -= run;
        }
    }
}

static void cpu_copy(word sx, word sy, word dx, word dy, word w, word h)
{
    for (; h; h--, sy++, dy++) {
        line_io(sx, sy, w, line_buf, 0);
        line_io(dx, dy, w, line_buf, 1);
    }
}

/* ---- the engine ----------------------------------------------------------- */

static int wait_idle(void)
{
    dword n = 2000000UL;
    while (r8(ACL_STATUS) & 0x06)       /* RDST (busy) or XYST */
        if (!--n) { timeouts++; return 0; }
    return 1;
}

static void start(dword dst)
{
    w32(ACL_DST_ADDR, dst);
    if (!is_w32p) w8(ACL_OSR, 0x09);    /* START_ACL of tseng_acl.h */
}

/* x count: W32p counts (w - 1) pixels in bytes, W32/W32i w bytes - 1 */
static word xcount(word w)
{
    return is_w32p ? (w - 1) * bypp : w * bypp - 1;
}

static void eng_init(void)
{
    /* terminate anything running, as tseng_terminate_acl */
    if (r8(ACL_STATUS) & 0x06) {
        w8(ACL_SUSPEND, 0x00); w8(ACL_SUSPEND, 0x01); wait_idle();
        w8(ACL_SUSPEND, 0x00); w8(ACL_SUSPEND, 0x10); wait_idle();
        w8(ACL_SUSPEND, 0x00);
    }
    w8(ACL_INT_STAT, 0x0E);
    w8(ACL_INT_MASK, 0x04);
    w8(ACL_INT_STAT, 0x00);
    w8(ACL_STATUS, 0x00);
    w8(ACL_RELOAD, 0x00);
    w8(ACL_SYNC, 0x01);
    w8(ACL_ROUTING, 0x00);
    if (is_w32p) {
        w16(ACL_NQ_X, 0); w16(ACL_NQ_Y, 0);
        w8(ACL_PIX_DEPTH, (byte) ((bypp - 1) << 4));
        w8(ACL_OSR, 0x10);
    } else {
        w16(ACL_X_POS, 0); w16(ACL_Y_POS, 0);
        w8(ACL_OSR, 0x00);
        w8(ACL_VBS, 0x00);
    }
    w16(ACL_DST_YOFF, pitch - 1);
    w8(ACL_XY_DIR, 0);
    w8(MMU_CONTROL, 0x70);              /* apertures linear, none to the ACL */
    w32(MMU_BASE0, scratch);
}

/* the colour, 8 bytes at the scratch address through MMU aperture 0 */
static void set_color(word c)
{
    word far *p = (word far *) MK_FP(MMUSEG, 0);
    int i;
    if (bypp == 1) c = (c & 0xFF) | (c << 8);
    wait_idle();
    for (i = 0; i < 4; i++) p[i] = c;
}

static void eng_fill(word x, word y, word w, word h, word c)
{
    set_color(c);
    w8(ACL_FG_ROP, 0xCC);               /* source copy */
    w8(ACL_ROUTING, 0x00);
    w32(ACL_SRC_ADDR, scratch);
    w16(ACL_SRC_YOFF, 3);
    w8(ACL_SRC_WRAP, is_w32p ? 0x02 : 0x12);
    w8(ACL_XY_DIR, 0);
    w16(ACL_X_COUNT, xcount(w));
    w16(ACL_Y_COUNT, h - 1);
    start((dword) y * pitch + (dword) x * bypp);
    wait_idle();
}

static void eng_copy(word sx, word sy, word dx, word dy, word w, word h)
{
    dword src, dst;
    byte dir = 0;
    if (sy < dy) dir |= 2;
    if (sy == dy && sx < dx) dir |= 1;
    src = (dword) sy * pitch;
    dst = (dword) dy * pitch;
    if (dir & 2) {
        src += (dword) (h - 1) * pitch;
        dst += (dword) (h - 1) * pitch;
    }
    if (dir & 1) {
        src += (dword) (sx + w) * bypp - 1;
        dst += (dword) (dx + w) * bypp - 1;
    } else {
        src += (dword) sx * bypp;
        dst += (dword) dx * bypp;
    }
    wait_idle();
    w8(ACL_FG_ROP, 0xCC);
    w8(ACL_ROUTING, 0x00);
    w8(ACL_SRC_WRAP, 0x77);
    w16(ACL_SRC_YOFF, pitch - 1);
    w8(ACL_XY_DIR, dir);
    w16(ACL_X_COUNT, xcount(w));
    w16(ACL_Y_COUNT, h - 1);
    w32(ACL_SRC_ADDR, src);
    start(dst);
    wait_idle();
}

/* W32p Bresenham line, (x1,y1) to (x2,y2), both ends drawn */
static void eng_line(int x1, int y1, int x2, int y2, word c)
{
    int dx = x2 - x1, dy = y2 - y1;
    byte dir = 0x80;
    dword dst = (dword) y1 * pitch + (dword) x1 * bypp;
    set_color(c);
    w8(ACL_FG_ROP, 0xCC);
    w8(ACL_ROUTING, 0x00);
    w32(ACL_SRC_ADDR, scratch);
    w16(ACL_SRC_YOFF, 3);
    w8(ACL_SRC_WRAP, 0x02);
    if (dx < 0) { dir |= 1; dx = -dx; dst += bypp - 1; }
    if (dy < 0) { dir |= 2; dy = -dy; }
    if (dx >= dy) {
        dir |= 4;
        w16(ACL_X_COUNT, dx * bypp); w16(ACL_Y_COUNT, 0xFFF);
        w16(ACL_DMINOR, dy); w16(ACL_DMAJOR, dx);
    } else {
        w16(ACL_X_COUNT, 0xFFF); w16(ACL_Y_COUNT, dy);
        w16(ACL_DMINOR, dx); w16(ACL_DMAJOR, dy);
    }
    w16(ACL_ERR_TERM, 0);
    w8(ACL_XY_DIR, dir);
    start(dst);
    wait_idle();
}

static int check_rect(word x, word y, word w, word h, word c, const char *what)
{
    word i, j, bad = 0, fx = 0, fy = 0, fv = 0;
    for (j = 0; j < h; j++)
        for (i = 0; i < w; i++) {
            word v = get_px(x + i, y + j);
            if (v != c) { if (!bad) { fx = i; fy = j; fv = v; } bad++; }
        }
    /* the frame around must be untouched (background 0) */
    for (i = x ? 0 : 1; i < w + 2 && x + i - 1 < xres; i++) {
        if (y && get_px(x + i - 1, y - 1) != 0) bad++;
        if (get_px(x + i - 1, y + h) != 0) bad++;
    }
    for (j = 0; j < h; j++) {
        if (x && get_px(x - 1, y + j) != 0) bad++;
        if (x + w < xres && get_px(x + w, y + j) != 0) bad++;
    }
    if (bad) say("  %-28s FAIL: %u bad, first (%u,%u)=%X want %X\n",
                 what, bad, fx, fy, fv, c);
    else     say("  %-28s ok\n", what);
    return bad == 0;
}

static word pat(word x, word y)
{
    word v = (x * 7 + y * 13) ^ (y << 3);
    return bypp == 2 ? (v * 0x9E37U) | 1 : (v & 0xFF) | 1;
}

static int copy_test(word sx, word sy, word dx, word dy, word w, word h,
                     const char *what)
{
    word i, j, bad = 0;
    cpu_fill(0, 0, xres, 200, 0);
    for (j = 0; j < h; j++)
        for (i = 0; i < w; i++) put_px(sx + i, sy + j, pat(i, j));
    eng_copy(sx, sy, dx, dy, w, h);
    for (j = 0; j < h; j++)
        for (i = 0; i < w; i++)
            if (get_px(dx + i, dy + j) != pat(i, j)) bad++;
    if (bad) say("  %-28s FAIL: %u bad\n", what, bad);
    else     say("  %-28s ok\n", what);
    return bad == 0;
}

static word ticks(void) { return *(word far *) MK_FP(0x40, 0x6C); }

static int line_test(int x1, int y1, int x2, int y2, const char *what)
{
    int dx = abs(x2 - x1), dy = abs(y2 - y1), n = (dx > dy ? dx : dy) + 1;
    int i, hit = 0, other = 0;
    word x, y;
    cpu_fill(0, 0, xres, 200, 0);
    eng_line(x1, y1, x2, y2, 0x2A);
    for (y = 0; y < 200; y++)
        for (x = 0; x < 200 && x < xres; x++)
            if (get_px(x, y)) other++;
    /* every step along the major axis must have exactly one pixel on the
       ideal line +- 1 */
    for (i = 0; i < n; i++) {
        long t = n > 1 ? (long) i : 0;
        int px = x1 + (int) ((long) (x2 - x1) * t / (n - 1 ? n - 1 : 1));
        int py = y1 + (int) ((long) (y2 - y1) * t / (n - 1 ? n - 1 : 1));
        int k, found = 0;
        for (k = -1; k <= 1 && !found; k++)
            if (dx >= dy) found = get_px(px, py + k) != 0;
            else          found = get_px(px + k, py) != 0;
        hit += found;
    }
    say("  %-28s %d of %d steps on the line, %d pixels set%s\n", what, hit, n,
        other, (hit == n && other == n) ? "  ok" : "  FAIL");
    return hit == n && other == n;
}

static int engine_test(word mode)
{
    union REGS r;
    word t0, n, ok = 1;
    dword ce, cc;

    memset(&tm, 0, sizeof tm);
    if (vbe_call(0x4F01, 0, mode, &tm) != 0x004F || !(tm.attr & 1)) {
        say("engine   mode %X not available\n", mode);
        return 0;
    }
    if (tm.bpp != 8 && tm.bpp != 15 && tm.bpp != 16) {
        say("engine   mode %X has %u bpp: only 8, 15 and 16\n", mode, tm.bpp);
        return 0;
    }
    if (vbe_call(0x4F02, mode, 0, 0) != 0x004F) {
        say("engine   mode %X: set failed\n", mode);
        return 0;
    }
    pitch = tm.bpl; xres = tm.xres; yres = tm.yres; bypp = tm.bpp > 8 ? 2 : 1;
    winseg = tm.segA ? tm.segA : 0xA000;
    for (gran_shift = 0; (64 >> gran_shift) > tm.gran && gran_shift < 6;
         gran_shift++) ;
    cur_bank = 0xFFFF;
    vram = (dword) *(word *) (vbeinfo + 18) * 65536UL;
    scratch = vram - 1024;
    unlock();
    say("engine   mode %X %ux%u %u bpp, pitch %u, window %04X gran %uK, "
        "GR06 %02X, CRTC 36h %02X\n", mode, xres, yres, tm.bpp, pitch, winseg,
        tm.gran, (outp(0x3CE, 6), inp(0x3CF)), crtc_rd(0x36));
    crtc_wr(0x36, crtc_rd(0x36) | 0x08);        /* MMU and registers on */
    say("         CRTC 36h now %02X, status %02X\n", crtc_rd(0x36),
        r8(ACL_STATUS));
    eng_init();
    w32(MMU_BASE1, 0x12345678UL);
    say("         MMU base 1 reads %08lX (wrote 12345678)\n", r32(MMU_BASE1));
    w32(MMU_BASE1, 0);

    cpu_fill(0, 0, xres, 200, 0);
    eng_fill(10, 10, 40, 30, bypp == 2 ? 0xF81F : 0x2A);
    ok &= check_rect(10, 10, 40, 30, bypp == 2 ? 0xF81F : 0x2A, "fill 40x30");
    cpu_fill(0, 0, xres, 200, 0);
    eng_fill(3, 7, 1, 1, 0x55);
    ok &= check_rect(3, 7, 1, 1, 0x55, "fill 1x1");
    cpu_fill(0, 0, xres, 200, 0);
    eng_fill(1, 1, 7, 5, bypp == 2 ? 0x1234 : 0x77);
    ok &= check_rect(1, 1, 7, 5, bypp == 2 ? 0x1234 : 0x77, "fill 7x5 odd");
    cpu_fill(0, 0, xres, yres, 0);
    eng_fill(0, 60, xres, 70, 0x33);            /* crosses a bank at 8 bpp */
    ok &= check_rect(0, 60, xres, 70, 0x33, "fill full width, 70 lines");

    ok &= copy_test(10, 10, 100, 40, 50, 40, "copy right/down");
    ok &= copy_test(100, 40, 10, 10, 50, 40, "copy left/up");
    ok &= copy_test(10, 10, 30, 10, 50, 40, "copy overlap right");
    ok &= copy_test(30, 10, 10, 10, 50, 40, "copy overlap left");
    ok &= copy_test(10, 10, 10, 30, 50, 40, "copy overlap down");
    ok &= copy_test(10, 30, 10, 10, 50, 40, "copy overlap up");

    if (is_w32p) {
        line_test(10, 10, 150, 60, "line x-major right/down");
        line_test(150, 60, 10, 10, "line x-major left/up");
        line_test(20, 10, 60, 180, "line y-major down");
        line_test(60, 180, 20, 10, "line y-major up");
        line_test(10, 100, 150, 100, "line horizontal");
        line_test(30, 10, 30, 150, "line vertical");
    }

    /* timing: 100x100 fills and copies, engine against CPU */
    t0 = ticks();
    for (n = 0; n < 200; n++) eng_fill(200, 100, 100, 100, n);
    ce = (word) (ticks() - t0);
    t0 = ticks();
    for (n = 0; n < 200; n++) cpu_fill(200, 100, 100, 100, n);
    cc = (word) (ticks() - t0);
    say("  200 fills 100x100: engine %lu ticks, CPU %lu ticks\n", ce, cc);
    t0 = ticks();
    for (n = 0; n < 100; n++) eng_copy(200, 100, 320, 120, 100, 100);
    ce = (word) (ticks() - t0);
    t0 = ticks();
    for (n = 0; n < 100; n++) cpu_copy(200, 100, 320, 120, 100, 100);
    cc = (word) (ticks() - t0);
    say("  100 copies 100x100: engine %lu ticks, CPU %lu ticks\n", ce, cc);
    say("  engine wait timeouts: %lu\n", timeouts);
    say("engine   %s\n", ok ? "all fill and copy tests passed" :
                               "SOME TESTS FAILED");

    r.x.ax = 0x0003; int86(0x10, &r, &r);
    return ok;
}

int main(int argc, char **argv)
{
    word mode = 0x101;
    int listonly = 0, i;
    for (i = 1; i < argc; i++) {
        if (!stricmp(argv[i], "/L")) listonly = 1;
        else mode = (word) strtoul(argv[i], 0, 16);
    }
    logf = fopen("W32PROBE.TXT", "w");
    say("W32PROBE 0.1\n");
    probe_chip();
    memset(vbeinfo, 0, sizeof vbeinfo);
    memcpy(vbeinfo, "VBE2", 4);
    if (vbe_call(0x4F00, 0, 0, vbeinfo) != 0x004F) say("vesa     none\n");
    else list_modes();
    if (!listonly && w32type >= 0) engine_test(mode);
    if (logf) fclose(logf);
    fputs(out, stdout);
    return 0;
}
