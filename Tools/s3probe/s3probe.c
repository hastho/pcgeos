/*
 * S3PROBE.EXE - can the 2D engine of this S3 card draw in a VESA mode with
 * 8, 15 or 16 bits per pixel?
 *
 * A bring-up and benchmark tool for the PC/GEOS S3 video driver
 * (Driver/Video/VGAlike/S3).  It does, in this order:
 *
 *   1. Identify the chip: unlock CR38/CR39, read CR30 (and CR2D/CR2E/CR2F on
 *      Trio-era chips, CR30 >= E0h).
 *   2. List the modes of the VESA BIOS, then ask it for the mode (default
 *      103h, 800x600x8) and set it.
 *   3. Prepare the engine the way the XFree86 3.3.6 S3 server did for the
 *      86C911/924/801/805/928 (xc/programs/Xserver/hw/xfree86/accel/s3/
 *      s3init.c): CR40 bit 0 (enhanced register access, plus bit 3 on the
 *      911/924), the line pitch (CR13/CR51, and CR50 on 801 and later), and
 *      ADVFUNC_CNTL.  The 911 and 924 engine knows only a 1024-pixel pitch,
 *      so the line pitch is set to 1024 bytes there; /P does it on any chip.
 *      In a 15 or 16-bit mode CR50 bits 5-4 select 2-byte pixels, as
 *      XFree86 does for the 801 and later; the 911 and 924 have no 16-bit
 *      engine.
 *   4. Draw with the engine and read the pixels back through the VESA
 *      window: a solid rectangle fill, then a screen-to-screen BitBLT in
 *      each of the four directions (overlapping copies).
 *   5. Draw lines in all directions with the engine and compare each pixel
 *      with the line that the GEOS driver (VidCom VidLineDDA) draws, once
 *      for each of the two known error term rules.
 *   6. Time the engine against the CPU for the same work.
 *
 * Everything is written to S3PROBE.TXT and to the screen after the text mode
 * is back.  Nothing is changed for good: the text mode is set again at the
 * end, ADVFUNC_CNTL is cleared and CR38/CR39/CR40 are put back.
 *
 * Usage:  S3PROBE [mode] [/P] [/N]
 *         mode  VESA mode in hex, 8, 15 or 16 bits per pixel (default 103)
 *         /P    force a 1024-byte line pitch on every chip
 *         /N    do not set the pitch at all, keep what the BIOS set
 *
 * Build (Open Watcom, 16 bit):
 *   wcl -ms -bt=dos -os -fe=s3probe.exe s3probe.c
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

/* Engine registers, 8514/A I/O map (regs3.h of XFree86 3.3.6) */
#define SUBSYS_CNTL     0x42E8
#define ADVFUNC_CNTL    0x4AE8
#define CUR_Y           0x82E8
#define CUR_X           0x86E8
#define DESTY_AXSTP     0x8AE8
#define DESTX_DIASTP    0x8EE8
#define ERR_TERM        0x92E8
#define MAJ_AXIS_PCNT   0x96E8
#define GP_STAT         0x9AE8
#define CMD             0x9AE8
#define FRGD_COLOR      0xA6E8
#define WRT_MASK        0xAAE8
#define RD_MASK         0xAEE8
#define BKGD_MIX        0xB6E8
#define FRGD_MIX        0xBAE8
#define MULTIFUNC_CNTL  0xBEE8

#define MIN_AXIS_PCNT   0x0000
#define SCISSORS_T      0x1000
#define SCISSORS_L      0x2000
#define SCISSORS_B      0x3000
#define SCISSORS_R      0x4000
#define PIX_CNTL        0xA000

#define GPBUSY          0x0200
#define CMD_RECT        0x4000
#define CMD_BITBLT      0xC000
#define CMD_LINE        0x2000
#define YMAJAXIS        0x0040
#define INC_Y           0x0080
#define INC_X           0x0020
#define DRAW            0x0010
#define PLANAR          0x0002
#define WRTDATA         0x0001
#define FSS_FRGDCOL     0x0020
#define FSS_BITBLT      0x0060
#define MIX_SRC         0x0007

#define CRTC            0x3D4

static FILE *logf;
static char  out[8192];
static int   outlen;

static void say(const char *fmt, ...)
{
    va_list ap;
    char line[256];

    va_start(ap, fmt);
    vsprintf(line, fmt, ap);
    va_end(ap);
    if (logf) fputs(line, logf);
    if (outlen + strlen(line) < sizeof(out) - 1) {
        strcpy(out + outlen, line);
        outlen += strlen(line);
    }
}

static byte cr_in(byte i)          { outp(CRTC, i); return (byte) inp(CRTC + 1); }
static void cr_out(byte i, byte v) { outp(CRTC, i); outp(CRTC + 1, v); }

/* ------------------------------------------------------------------ VESA */

#pragma pack(1)
typedef struct {
    word  attr;     byte winA, winB;  word gran, size, segA, segB;
    dword func;     word bpl, xres, yres;
    byte  cw, ch, planes, bpp, banks, model, bsize, pages, res;
    byte  pad[225];
} ModeInfo;
#pragma pack()

static ModeInfo mi;
static byte     vbeinfo[512];
static word     cur_bank = 0xFFFF;
static word     gran_shift;             /* bank = offset >> 16, times 64/gran */
static word     winseg;
static word     pitch;                  /* bytes per line in use */
static word     bypp = 1;               /* bytes per pixel: 1 or 2 */

static int vbe_call(word ax, word bx, word cx, void far *buf)
{
    union REGS r; struct SREGS s;

    memset(&s, 0, sizeof s);
    segread(&s);
    r.x.ax = ax; r.x.bx = bx; r.x.cx = cx;
    r.x.di = FP_OFF(buf); s.es = FP_SEG(buf);
    int86x(0x10, &r, &r, &s);
    return r.x.ax;
}

static void set_bank(word b)
{
    union REGS r;

    if (b == cur_bank) return;
    cur_bank = b;
    r.x.ax = 0x4F05; r.x.bx = 0; r.x.dx = b << gran_shift;
    int86(0x10, &r, &r);
}

static byte far *pix(word x, word y)
{
    dword o = (dword) y * pitch + (dword) x * bypp;
    set_bank((word) (o >> 16));
    return (byte far *) MK_FP(winseg, (word) o);
}

/* One pixel, 8 or 16 bits; a 2-byte pixel never crosses a bank (even
 * offsets, 64 KiB banks) */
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

/* Move one line part between the window and a near buffer; the line may
 * cross a bank boundary.  to_vram: buffer -> screen. */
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

static byte line_buf[2048];

/* What a software BitBLT has to do with one 64 KiB window: read a line into
 * system memory, write it back.  Top to bottom, no overlap handling. */
static void cpu_copy(word sx, word sy, word dx, word dy, word w, word h)
{
    for (; h; h--, sy++, dy++) {
        line_io(sx, sy, w, line_buf, 0);
        line_io(dx, dy, w, line_buf, 1);
    }
}

/* ---------------------------------------------------------------- engine */

static dword idle_timeouts;

static int wait_idle(void)
{
    dword n = 2000000UL;
    while (inpw(GP_STAT) & GPBUSY)
        if (!--n) { idle_timeouts++; return 0; }
    return 1;
}

static void wait_queue(int slots)
{
    /* GP_STAT bits 7..0: FIFO slot 1..8 still in use, 0x0100 >> v */
    word mask = (word) (0x0100 >> slots);
    dword n = 2000000UL;
    while (inpw(GP_STAT) & mask)
        if (!--n) { idle_timeouts++; return; }
}

static void eng_fill(word x, word y, word w, word h, word c)
{
    wait_queue(7);
    outpw(FRGD_COLOR, c);
    outpw(FRGD_MIX, FSS_FRGDCOL | MIX_SRC);
    outpw(CUR_X, x);
    outpw(CUR_Y, y);
    outpw(MAJ_AXIS_PCNT, w - 1);
    outpw(MULTIFUNC_CNTL, MIN_AXIS_PCNT | (h - 1));
    outpw(CMD, CMD_RECT | INC_Y | INC_X | DRAW | PLANAR | WRTDATA);
}

/* Copy w x h from (sx,sy) to (dx,dy); the direction follows the overlap. */
static void eng_copy(word sx, word sy, word dx, word dy, word w, word h)
{
    word dir = 0;

    if (dx <= sx) dir |= INC_X; else { sx += w - 1; dx += w - 1; }
    if (dy <= sy) dir |= INC_Y; else { sy += h - 1; dy += h - 1; }
    wait_queue(7);
    outpw(FRGD_MIX, FSS_BITBLT | MIX_SRC);
    outpw(CUR_X, sx);
    outpw(CUR_Y, sy);
    outpw(DESTX_DIASTP, dx);
    outpw(DESTY_AXSTP, dy);
    outpw(MAJ_AXIS_PCNT, w - 1);
    outpw(MULTIFUNC_CNTL, MIN_AXIS_PCNT | (h - 1));
    outpw(CMD, CMD_BITBLT | dir | DRAW | PLANAR | WRTDATA);
}

/*
 * A line the way the PC/GEOS S3 driver draws it (S3EngLine): the major
 * axis is x unless |dy| > |dx|, error term 2*minor - major, one less when
 * the line runs back along the major axis.  Without its first pixel the
 * first step is taken here and the engine starts at the second pixel.
 * bias 0: the diagonal step on e >= 0 (data book); bias 1: on e >=
 * MAJ_AXIS_PCNT (86Box), so the length is added to e.
 */
static void eng_line(int x1, int y1, int x2, int y2, int skip, int bias, word c)
{
    word cmd = CMD_LINE | DRAW | PLANAR | WRTDATA;
    int adx, ady, maj, min, back, e, k1, k2;

    adx = x2 - x1; if (adx >= 0) cmd |= INC_X; else adx = -adx;
    ady = y2 - y1; if (ady >= 0) cmd |= INC_Y; else ady = -ady;
    if (adx >= ady) { maj = adx; min = ady; back = !(cmd & INC_X); }
    else { maj = ady; min = adx; back = !(cmd & INC_Y); cmd |= YMAJAXIS; }
    k1 = 2 * min; k2 = 2 * min - 2 * maj; e = k1 - maj - back;
    if (skip) {
        int sx = (cmd & INC_X) ? 1 : -1, sy = (cmd & INC_Y) ? 1 : -1;
        if (!maj) return;
        maj--;
        if (cmd & YMAJAXIS) y1 += sy; else x1 += sx;
        if (e >= 0) { if (cmd & YMAJAXIS) x1 += sx; else y1 += sy; e += k2; }
        else e += k1;
    }
    if (bias) e += maj;
    wait_queue(5);
    outpw(CUR_X, x1);
    outpw(CUR_Y, y1);
    outpw(ERR_TERM, e);
    outpw(DESTY_AXSTP, k1);
    outpw(DESTX_DIASTP, k2);
    wait_queue(4);
    outpw(MAJ_AXIS_PCNT, maj);
    outpw(FRGD_COLOR, c);
    outpw(FRGD_MIX, FSS_FRGDCOL | MIX_SRC);
    outpw(CMD, cmd);
}

/*
 * The pixels of VidLineDDA (Driver/Video/VidCom/vidcomLine.asm), one by one:
 * DDA_X steps diagonally on d >= 0 when it runs left to right and on d > 0
 * when it runs right to left (the jl/jle switch); DDA_Y the same with y.
 * Each pixel is marked in a w x h map with its origin at (ox, oy).
 */
static void ref_line(int x1, int y1, int x2, int y2, int skip,
                     byte *map, int ox, int oy, int w)
{
    int sx = x2 >= x1 ? 1 : -1, sy = y2 >= y1 ? 1 : -1;
    int adx = (x2 - x1) * sx, ady = (y2 - y1) * sy;
    int x = x1, y = y1, d, first = 1;

    if (adx >= ady) {
        d = 2 * ady - adx;
        for (;;) {
            if (!(first && skip)) map[(y - oy) * w + (x - ox)] = 1;
            first = 0;
            if (x == x2) break;
            if (sx > 0 ? d >= 0 : d > 0) { y += sy; d -= 2 * adx; }
            x += sx; d += 2 * ady;
        }
    } else {
        d = 2 * adx - ady;
        for (;;) {
            if (!(first && skip)) map[(y - oy) * w + (x - ox)] = 1;
            first = 0;
            if (y == y2) break;
            if (sy > 0 ? d >= 0 : d > 0) { x += sx; d -= 2 * ady; }
            y += sy; d += 2 * adx;
        }
    }
}

/* ------------------------------------------------------------------ main */

static word ticks(void) { return *(word far *) MK_FP(0x40, 0x6C); }

static const char *family(byte id)
{
    switch (id & 0xF0) {
    case 0x80: return id == 0x81 ? "86C911" : id == 0x82 ? "86C911A/924" :
                      "86C911 family";
    case 0x90: return "86C928";
    case 0xA0: return (id & 0x0F) >= 8 ? "86C805i" : "86C801/805";
    case 0xB0: return "86C928PCI";
    case 0xC0: return "Vision864";
    case 0xD0: return "Vision964";
    case 0xE0: return "Trio32/64 or later";
    }
    return "unknown";
}

/* The chips with CR30 = E1h tell themselves apart in CR2D/CR2E (the PCI
 * device ID); names and IDs from regs3.h of XFree86 3.3.6 */
static const char *device(byte d, byte e, byte rev)
{
    word id = ((word) d << 8) | e;
    switch (id) {
    case 0x8810: return "Trio32";
    case 0x8811: return rev & 0x40 ? "Trio64V+" : "Trio64";
    case 0x8812: return "Aurora64V+";
    case 0x8814: return "Trio64UV+";
    case 0x8880: return "Vision866";
    case 0x8890: return "Vision868";
    case 0x88B0: return "86C928PCI";
    case 0x88F0: return "Vision968";
    case 0x8901: return "Trio64V2";
    case 0x8902: return "PLATO/PX";
    case 0x5631: return "ViRGE (not for this driver)";
    case 0x883D: return "ViRGE/VX (not for this driver)";
    case 0x8A01: return "ViRGE/DX/GX (not for this driver)";
    }
    return "unknown";
}

/* All modes of the VESA BIOS with more than 4 bits per pixel, four to a
 * line: number, size, bits (15 for a 16-bit mode with 5 green bits) */
static void list_modes(void)
{
    word far *m = *(word far * far *) (vbeinfo + 14);
    int n = 0, k;
    char item[24];

    for (k = 0; k < 128 && *m != 0xFFFF; k++, m++) {
        word bits;
        if (vbe_call(0x4F01, 0, *m, &mi) != 0x004F || !(mi.attr & 1)) continue;
        if (!(mi.attr & 2) || mi.bpp < 8) continue;
        bits = mi.bpp;
        if (bits == 16 && mi.pad[2] == 5) bits = 15;   /* green mask size */
        sprintf(item, "%03Xh %ux%ux%u", *m, mi.xres, mi.yres, bits);
        say("%s%-19s", n % 4 ? "" : n ? "\n         " : "modes    ", item);
        n++;
    }
    say(n ? "\n" : "modes    none with mode information\n");
}

static int  check_rect(word x, word y, word w, word h, word c, const char *what);

static word  pat(word x, word y)
{
    word p = ((x * 7 + y * 13) & 0xFF) | 1;
    return bypp == 2 ? (p | (word) ((x * 3 + y * 5) & 0x7F) << 8) : p;
}
#define FILL_COLOR      (bypp == 2 ? 0xA55A : 0x5A)
#define LINE_COLOR      (bypp == 2 ? 0x7C1F : 0x3C)

int main(int argc, char **argv)
{
    word mode = 0x103, i;
    int  force = 0, keep = 0, old;
    byte id, c38, c39, c40, c13, c31, c43, c50, c51, c58, c35, c3a;
    byte s40;
    word t0, t1, n;
    int  fails = 0;

    for (i = 1; i < argc; i++) {
        if (!stricmp(argv[i], "/P")) force = 1;
        else if (!stricmp(argv[i], "/N")) keep = 1;
        else mode = (word) strtoul(argv[i], NULL, 16);
    }
    logf = fopen("S3PROBE.TXT", "w");
    say("S3PROBE 1.3  mode %03Xh%s%s\n", mode, force ? " /P" : "", keep ? " /N" : "");

    /* 1. identify */
    c38 = cr_in(0x38); c39 = cr_in(0x39);
    cr_out(0x38, 0x48); cr_out(0x39, 0xA5);
    id = cr_in(0x30);
    old = id < 0xE0;
    say("chip     CR30=%02X  %s\n", id, family(id));
    if (!old) {
        byte d = cr_in(0x2D), e = cr_in(0x2E), f = cr_in(0x2F);
        say("         CR2D=%02X CR2E=%02X CR2F=%02X  %s\n", d, e, f, device(d, e, f));
    }
    say("         CR36=%02X (memory/bus straps)  CR38/39 were %02X/%02X\n",
        cr_in(0x36), c38, c39);
    if ((id & 0xF0) < 0x80 || id == 0xFF) {
        say("no S3 chip answered - stop\n");
        goto done;
    }

    /* 2. VESA */
    memcpy(vbeinfo, "VBE2", 4);
    if (vbe_call(0x4F00, 0, 0, vbeinfo) != 0x004F || memcmp(vbeinfo, "VESA", 4)) {
        say("no VESA BIOS (4F00h) - load the card's VBE TSR first\n");
        goto done;
    }
    say("vesa     version %X.%X, %u KiB\n", vbeinfo[5], vbeinfo[4],
        *(word *) (vbeinfo + 18) * 64);
    list_modes();
    if (vbe_call(0x4F01, 0, mode, &mi) == 0x004F && (mi.attr & 1) && !(mi.attr & 2)) {
        /* VBE 1.0 may leave out the resolution fields (attribute bit 1
         * clear); the standard mode numbers define them */
        static const word std[][3] = { {0x100, 640, 400}, {0x101, 640, 480},
                                       {0x103, 800, 600}, {0x105, 1024, 768},
                                       {0x107, 1280, 1024} };
        for (i = 0; i < 5; i++)
            if (std[i][0] == mode) {
                mi.xres = std[i][1]; mi.yres = std[i][2]; mi.bpp = 8; mi.bpl = 0;
                mi.pad[2] = 0;
                say("vesa     no extended mode info, standard mode %03Xh assumed\n", mode);
            }
    }
    if (!(mi.attr & 1) || (mi.bpp != 8 && mi.bpp != 15 && mi.bpp != 16)) {
        say("mode %03Xh not available in 8, 15 or 16 bpp (attr %04X bpp %u)\n", mode, mi.attr, mi.bpp);
        goto done;
    }
    if (mi.bpp != 8) {
        bypp = 2;
        if (mi.bpp == 16 && mi.pad[2] == 5) mi.bpp = 15;
        if ((id & 0xF0) == 0x80) {
            say("mode %03Xh: the 911/924 engine has no 2-byte pixels - stop\n", mode);
            goto done;
        }
    }
    say("mode     %ux%ux%u, %u bytes/line, window %u KiB gran %u KiB at %04X\n",
        mi.xres, mi.yres, mi.bpp, mi.bpl, mi.size, mi.gran, mi.segA);
    if (mi.gran == 0 || 64 % mi.gran) { say("odd granularity - stop\n"); goto done; }
    for (gran_shift = 0; (64 >> gran_shift) != mi.gran; gran_shift++) ;
    winseg = mi.segA ? mi.segA : 0xA000;

    if (vbe_call(0x4F02, mode, 0, NULL) != 0x004F) { say("4F02h failed\n"); goto done; }
    cr_out(0x38, 0x48); cr_out(0x39, 0xA5);
    c13 = cr_in(0x13); c31 = cr_in(0x31); c35 = cr_in(0x35); c3a = cr_in(0x3A);
    c40 = cr_in(0x40); c43 = cr_in(0x43); c50 = cr_in(0x50); c51 = cr_in(0x51);
    c58 = cr_in(0x58);
    if (mi.bpl == 0) {
        /* CR13 counts 8 bytes in these modes; bits 9-8 in CR51 5-4 */
        mi.bpl = (word) (c13 | ((c51 & 0x30) << 4)) << 3;
        say("mode     pitch from CR13/CR51: %u bytes\n", mi.bpl);
    }
    say("bios set CR13=%02X CR31=%02X CR35=%02X CR3A=%02X CR40=%02X CR43=%02X\n"
        "         CR50=%02X CR51=%02X CR58=%02X\n",
        c13, c31, c35, c3a, c40, c43, c50, c51, c58);

    /* 3. engine on, pitch */
    s40 = c40;
    if ((id & 0xF0) == 0x80) cr_out(0x40, (c40 & 0xF2) | 0x09);
    else                     cr_out(0x40, (c40 & 0xF6) | 0x01);

    pitch = mi.bpl;
    if (!keep && (force || (id & 0xF0) == 0x80 || mi.bpl != 1024 * bypp)) {
        word w = 1024;
        byte b50;
        if ((id & 0xF0) != 0x80 && !force) {
            /* 801/805/928 and later: the engine width can follow the mode */
            switch (mi.bpl / bypp) {
            case 640:  b50 = 0x40; w = 640;  break;
            case 800:  b50 = 0x80; w = 800;  break;
            case 1280: b50 = 0xC0; w = 1280; break;
            default:   b50 = 0x00; w = 1024; break;
            }
        } else b50 = 0x00;
        if (w * bypp != mi.bpl) {
            word wb = w * bypp;
            cr_out(0x13, (byte) (wb >> 3));
            cr_out(0x51, (byte) ((c51 & ~0x30) | ((wb >> 7) & 0x30)));
            cr_out(0x43, (byte) (c43 & ~0x04));
        }
        if ((id & 0xF0) != 0x80) {
            cr_out(0x50, (byte) ((c50 & ~0xF1) | b50 | (bypp == 2 ? 0x10 : 0)));
            cr_out(0x31, (byte) (c31 & ~0x02));
        }
        pitch = w * bypp;
    } else if (bypp == 2 && !keep)          /* the width is right: pixel size only */
        cr_out(0x50, (byte) ((c50 & ~0x30) | 0x10));
    outpw(ADVFUNC_CNTL, pitch == 1024 * bypp ? 0x0007 : 0x0003);
    outpw(SUBSYS_CNTL, 0x9000);
    outpw(SUBSYS_CNTL, 0x5000);
    say("engine   CR40=%02X CR13=%02X CR50=%02X CR51=%02X, pitch %u, GP_STAT=%04X\n",
        cr_in(0x40), cr_in(0x13), cr_in(0x50), cr_in(0x51), pitch / bypp, inpw(GP_STAT));

    wait_queue(8);
    outpw(MULTIFUNC_CNTL, SCISSORS_T | 0);
    outpw(MULTIFUNC_CNTL, SCISSORS_L | 0);
    outpw(MULTIFUNC_CNTL, SCISSORS_B | 0x7FF);
    outpw(MULTIFUNC_CNTL, SCISSORS_R | 0x7FF);
    outpw(MULTIFUNC_CNTL, PIX_CNTL | 0);
    outpw(WRT_MASK, 0xFFFF);
    outpw(RD_MASK, 0xFFFF);
    outpw(BKGD_MIX, 0x0003);

    /* 4. correctness */
    cpu_fill(0, 0, mi.xres, mi.yres, 0);
    eng_fill(13, 7, 101, 37, FILL_COLOR);
    if (!wait_idle()) say("fill     engine stays busy\n");
    fails += check_rect(13, 7, 101, 37, FILL_COLOR, "fill");
    fails += check_rect(13, 44, 101, 1, 0x00, "fill below");
    fails += check_rect(114, 7, 1, 37, 0x00, "fill right");
    fails += check_rect(12, 7, 1, 37, 0x00, "fill left");

    /* a pattern to copy */
    for (i = 0; i < 64; i++) {
        word x;
        for (x = 0; x < 96; x++) put_px(200 + x, 100 + i, pat(x, i));
    }
    {
        static const short d[4][2] = { {5, 3}, {-5, -3}, {7, -2}, {-6, 4} };
        static const char *nm[4] = { "copy +x+y", "copy -x-y", "copy +x-y", "copy -x+y" };
        int k;
        for (k = 0; k < 4; k++) {
            word x, y, bad = 0;
            word sx = 200, sy = 100;
            word dx = sx + d[k][0], dy = sy + d[k][1];
            /* fresh source each time, in a clean area */
            cpu_fill(180, 80, 140, 110, 0);
            for (y = 0; y < 64; y++) for (x = 0; x < 96; x++) put_px(sx + x, sy + y, pat(x, y));
            eng_copy(sx, sy, dx, dy, 96, 64);
            if (!wait_idle()) say("%s engine stays busy\n", nm[k]);
            for (y = 0; y < 64; y++) for (x = 0; x < 96; x++)
                if (get_px(dx + x, dy + y) != pat(x, y)) bad++;
            say("%-10s %s (%u of 6144 pixels wrong)\n", nm[k], bad ? "FAIL" : "ok", bad);
            if (bad) fails++;
        }
    }

    /* 5. lines from a centre to points around it, in every octant, with
     *    the ties dx = dy, and each one with and without its first pixel;
     *    once for each error term rule */
    {
        static const short v[] = { -50, -37, -20, -1, 0, 1, 20, 37, 50 };
        static const char *rule[2] = { "e >= 0 (data book)", "e >= length (86Box)" };
        static byte map[104 * 104];
        int a, b, skip, bias, good = -1;
        const int cx = 352, cy = 252, ox = 300, oy = 200, w = 104;

        for (bias = 0; bias < 2; bias++) {
            int bad_lines = 0, lines = 0;
            word bad = 0;
            for (a = 0; a < 9; a++) for (b = 0; b < 9; b++) for (skip = 0; skip < 2; skip++) {
                int x, y, wrong = 0;
                int x2 = cx + v[a], y2 = cy + v[b];

                cpu_fill(ox, oy, w, w, 0);
                memset(map, 0, sizeof(map));
                ref_line(cx, cy, x2, y2, skip, map, ox, oy, w);
                eng_line(cx, cy, x2, y2, skip, bias, LINE_COLOR);
                if (!wait_idle()) say("line     engine stays busy\n");
                for (y = 0; y < w; y++) for (x = 0; x < w; x++)
                    if ((get_px(ox + x, oy + y) == LINE_COLOR) != map[y * w + x]) wrong++;
                lines++;
                if (wrong) {
                    if (!bad_lines)
                        say("line     %s: first wrong (%d,%d) to (%d,%d)%s, %d pixels\n",
                            rule[bias], cx, cy, x2, y2, skip ? " without 1st" : "", wrong);
                    bad_lines++; bad += wrong;
                }
            }
            say("lines    %s: %s (%d of %d lines wrong, %u pixels)\n",
                rule[bias], bad_lines ? "no" : "ok", bad_lines, lines, bad);
            if (!bad_lines && good < 0) good = bias;
        }
        if (good < 0) { say("lines      FAIL: neither rule\n"); fails++; }
        else say("lines      ok, the engine follows %s\n", rule[good]);
    }

    /* 6. speed: 256x256 fills and copies */
    if (!fails) {
        word w = 256, h = 256;
        dword cpu_f, eng_f, cpu_c, eng_c;

        t0 = ticks(); while (ticks() == t0) ;
        t0 = ticks(); n = 0;
        do { cpu_fill(0, 0, w, h, n); n++; } while ((word) (ticks() - t0) < 18);
        cpu_f = (dword) n * 1820 / 18;          /* fills per 100 s */
        t0 = ticks(); while (ticks() == t0) ;
        t0 = ticks(); n = 0;
        do { eng_fill(0, 0, w, h, n); wait_idle(); n++; } while ((word) (ticks() - t0) < 18);
        eng_f = (dword) n * 1820 / 18;
        t0 = ticks(); while (ticks() == t0) ;
        t0 = ticks(); n = 0;
        do { cpu_copy(0, 0, 300, 0, w, h); n++; } while ((word) (ticks() - t0) < 18);
        cpu_c = (dword) n * 1820 / 18;
        t0 = ticks(); while (ticks() == t0) ;
        t0 = ticks(); n = 0;
        do { eng_copy(0, 0, 300, 0, w, h); wait_idle(); n++; } while ((word) (ticks() - t0) < 18);
        eng_c = (dword) n * 1820 / 18;
        say("speed    256x256 per second (1 s each):\n"
            "         fill  cpu %lu.%02lu  engine %lu.%02lu\n"
            "         copy  cpu %lu.%02lu  engine %lu.%02lu\n",
            cpu_f / 100, cpu_f % 100, eng_f / 100, eng_f % 100,
            cpu_c / 100, cpu_c % 100, eng_c / 100, eng_c % 100);
    }
    say("result   %s, %lu engine timeouts\n", fails ? "ENGINE FAILED" : "ENGINE OK", idle_timeouts);

    wait_idle();
    outpw(ADVFUNC_CNTL, 0);
    cr_out(0x40, s40);
done:
    {
        union REGS r; r.x.ax = 0x0003; int86(0x10, &r, &r);
    }
    cr_out(0x38, 0x48); cr_out(0x39, 0xA5);
    cr_out(0x39, c39); cr_out(0x38, c38);
    if (logf) fclose(logf);
    fputs(out, stdout);
    return fails ? 1 : 0;
}

static int check_rect(word x, word y, word w, word h, word c, const char *what)
{
    word i, j, bad = 0;
    word got = c;
    for (j = 0; j < h; j++)
        for (i = 0; i < w; i++) {
            word v = get_px(x + i, y + j);
            if (v != c) { if (!bad) got = v; bad++; }
        }
    say("%-10s %s", what, bad ? "FAIL" : "ok");
    if (bad) say(" (%u of %lu pixels, first %02X, want %02X)", bad, (dword) w * h, got, c);
    say("\n");
    return bad != 0;
}
