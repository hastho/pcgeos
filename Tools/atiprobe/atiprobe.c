/*
 * ATIPROBE.EXE - what does this ATI card offer a PC/GEOS video driver?
 *
 * A bring-up tool for the PC/GEOS ATI accelerated drivers (Mach8, Mach32,
 * Mach64), the counterpart of S3PROBE.  It does, in this order:
 *
 *   1. The ATI ROM: signature " 761295520" at C000:0030, board and ASIC
 *      bytes, BIOS version (as GetATIInformationBlock in the XFree86 3.3.6
 *      mach32/mach64 servers).
 *   2. A Mach64: SCRATCH_REG0 through sparse I/O at 2ECh, 1CCh or 1C8h, or
 *      block I/O at the I/O base of the PCI card; then CONFIG_CHIP_ID,
 *      CONFIG_STAT0, CONFIG_CNTL, MEM_CNTL.
 *   3. A Mach8 or Mach32: the 8514/A ERR_TERM register, the ATI
 *      ROM_ADDR_1 register, and READ_SRC_X to tell Mach8 from Mach32
 *      (mach32.c); then CONFIG_STATUS_1/2 and, on a Mach32, CHIP_ID.
 *   4. The VESA BIOS: version, memory and every mode with its size, depth,
 *      window and linear frame buffer.
 *
 *   5. On a Mach64: set the mode (VESA, or the ATI BIOS call A002h when the
 *      VESA BIOS refuses it), map the engine registers at B000:FC00 (the
 *      VGA aperture: CONFIG_CNTL bit 2, GR06 = 128K at A0000), prepare the
 *      engine as mach64InitEnvironment does, then fill, copy in the four
 *      directions and draw lines with it, read the pixels back through the
 *      VESA window and compare them; at last time the engine against the
 *      CPU.  The registers are written with 32-bit moves: a register that
 *      starts the engine must not be written in two halves.
 *
 * Steps 1-4 change nothing but the probe registers, which are put back.
 * Step 5 ends in text mode.  Everything goes to ATIPROBE.TXT and to the
 * screen.
 *
 * Usage:  ATIPROBE [mode] [/A] [/L]
 *         mode  VESA mode in hex, 8, 15 or 16 bits per pixel (default 105)
 *         /A    set the mode with the ATI BIOS (A002h) even if VESA has it
 *         /L    list only, no engine test
 *
 * Build (Open Watcom, 16 bit):
 *   wcl -ms -bt=dos -os -3 -fe=atiprobe.exe atiprobe.c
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

/* 32-bit port access (the 16-bit library has no inpd/outpd) */
dword inpd(word port);
#pragma aux inpd = \
    ".386" \
    "in eax, dx" \
    "mov edx, eax" \
    "shr edx, 16" \
    parm [dx] value [dx ax];
void outpd(word port, dword val);
#pragma aux outpd = \
    ".386" \
    "shl ebx, 16" \
    "mov bx, ax" \
    "mov eax, ebx" \
    "out dx, eax" \
    parm [dx] [ax bx] modify [ax bx];      /* ax = low word, bx = high word */

/* 8514/A and Mach8/Mach32 registers (regmach32.h of XFree86 3.3.6) */
#define SUBSYS_CNTL     0x42E8
#define ERR_TERM        0x92E8
#define DESTX_DIASTP    0x8EE8
#define GP_STAT         0x9AE8
#define EXT_FIFO_STATUS 0x9AEE
#define READ_SRC_X      0xDAEE
#define ROM_ADDR_1      0x52EE
#define CONFIG_STATUS_1 0x12EE
#define CONFIG_STATUS_2 0x16EE
#define CHIP_ID         0xFAEE
#define MEM_BNDRY       0x42EE
#define MEM_CFG         0x5EEE

/* Mach64 non-GUI registers: sparse I/O index, block I/O byte offset */
#define M64_SCRATCH0    0
#define M64_CHIP_ID     1
#define M64_STAT0       2
#define M64_CNTL        3
#define M64_MEM_CNTL    4
#define M64_GEN_TEST    5
#define M64_CRTC_GEN    6
static const byte m64sparse[] = { 0x10, 0x1B, 0x1C, 0x1A, 0x14, 0x19, 0x07 };
static const byte m64block[]  = { 0x80, 0xE0, 0xE4, 0xDC, 0xB0, 0xD0, 0x1C };

static FILE *logf;
static byte  vbeinfo[512];
static struct {
    word attr; byte wina, winb; word gran, size, segA, segB;
    dword func; word bpl, xres, yres; byte xch, ych, planes, bpp, banks,
    model, banksize, pages, res1;
    byte rmask, rpos, gmask, gpos, bmask, bpos, xmask, xpos, dcm;
    dword lfb; byte pad[212];
} mi;

static char  out[12288];
static int   outlen;

/* to the log file at once, to the screen at the end (graphics mode) */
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

/* ---- PCI BIOS ---------------------------------------------------------- */

static int pci_ok;

static word pci_rw(byte bus, byte devfn, byte reg)
{
    union REGS r;
    r.x.ax = 0xB109; r.h.bh = bus; r.h.bl = devfn; r.x.di = reg;
    int86(0x1A, &r, &r);
    return r.x.cx;
}

static dword pci_rd(byte bus, byte devfn, byte reg)
{
    return pci_rw(bus, devfn, reg) | ((dword) pci_rw(bus, devfn, reg + 2) << 16);
}

/* the first ATI display device on bus 0: returns devfn or -1 */
static int pci_find_ati(void)
{
    union REGS r;
    int dev;
    r.x.ax = 0xB101; r.x.di = 0;
    int86(0x1A, &r, &r);
    if (r.x.cflag || r.h.ah != 0 || r.x.dx != 0x4350) return -1;
    pci_ok = 1;
    for (dev = 0; dev < 32; dev++) {
        word ven = pci_rw(0, dev << 3, 0);
        if (ven == 0x1002 && (pci_rw(0, dev << 3, 0x0A) >> 8) == 3)
            return dev << 3;
    }
    return -1;
}

/* ---- Mach64 ------------------------------------------------------------ */

static word m64base;
static int  m64blockio;

static word m64port(int r)
{
    return m64blockio ? m64base + m64block[r] : m64base + (m64sparse[r] << 10);
}

static dword m64in(int r)  { return inpd(m64port(r)); }
static void  m64out(int r, dword v) { outpd(m64port(r), v); }

static int m64try(word base, int block)
{
    dword old, a, b;
    m64base = base; m64blockio = block;
    old = m64in(M64_SCRATCH0);
    m64out(M64_SCRATCH0, 0x55555555UL); a = m64in(M64_SCRATCH0);
    m64out(M64_SCRATCH0, 0xAAAAAAAAUL); b = m64in(M64_SCRATCH0);
    m64out(M64_SCRATCH0, old);
    return a == 0x55555555UL && b == 0xAAAAAAAAUL;
}

static const char *m64name(word t)
{
    static const struct { word id; const char *n; } tab[] = {
        { 0x00D7, "Mach64 GX" }, { 0x0057, "Mach64 CX" },
        { 0x4354, "Mach64 CT" }, { 0x4554, "Mach64 ET" },
        { 0x5654, "Mach64 VT" }, { 0x5655, "Mach64 VT3" },
        { 0x5656, "Mach64 VT4" }, { 0x4754, "Mach64 GT (3D Rage)" },
        { 0x4755, "3D Rage II+DVD" }, { 0x4756, "Rage IIC" },
        { 0x4757, "Rage IIC" }, { 0x475A, "Rage IIC" },
        { 0x4742, "Rage Pro" }, { 0x4744, "Rage Pro" }, { 0x4749, "Rage Pro" },
        { 0x4750, "Rage Pro" }, { 0x4751, "Rage Pro" },
        { 0x4C44, "Rage LT Pro" }, { 0x4C47, "Rage LT" },
        { 0x4C42, "Rage LT Pro" }, { 0x4C49, "Rage LT Pro" },
        { 0x4C50, "Rage LT Pro" },
        { 0x474C, "Rage XC" }, { 0x474D, "Rage XL" }, { 0x474E, "Rage XC" },
        { 0x474F, "Rage XL" }, { 0x4752, "Rage XL" }, { 0x4753, "Rage XC" },
        { 0x4C4D, "Rage Mobility" }, { 0x4C4E, "Rage Mobility" },
        { 0x4C52, "Rage Mobility" }, { 0x4C53, "Rage Mobility" },
    };
    int i;
    for (i = 0; i < sizeof tab / sizeof tab[0]; i++)
        if (tab[i].id == t) return tab[i].n;
    return "unknown Mach64";
}

static int probe_mach64(void)
{
    static const word sparse[] = { 0x2EC, 0x1CC, 0x1C8 };
    int devfn, i;
    dword id, st0, cntl, mem;

    devfn = pci_find_ati();
    if (devfn >= 0) {
        dword cmd = pci_rd(0, devfn, 4), bar0 = pci_rd(0, devfn, 0x10),
              bar1 = pci_rd(0, devfn, 0x14), bar2 = pci_rd(0, devfn, 0x18);
        say("pci      ATI device %04X at 0:%02X.%u, command %04X\n",
            pci_rw(0, devfn, 2), devfn >> 3, devfn & 7, (word) cmd);
        say("         BAR0 %08lX  BAR1 %08lX  BAR2 %08lX\n", bar0, bar1, bar2);
        if ((bar1 & 1) && m64try((word) (bar1 & 0xFFFC), 1))
            goto found;
    }
    for (i = 0; i < 3; i++)
        if (m64try(sparse[i], 0)) goto found;
    return 0;

found:
    id = m64in(M64_CHIP_ID); st0 = m64in(M64_STAT0);
    cntl = m64in(M64_CNTL); mem = m64in(M64_MEM_CNTL);
    say("mach64   %s I/O at %04Xh\n", m64blockio ? "block" : "sparse", m64base);
    say("chip     CONFIG_CHIP_ID=%08lX  %s, class %02X rev %02X\n", id,
        m64name((word) id), (byte) (id >> 16), (byte) (id >> 24));
    say("         CONFIG_STAT0=%08lX  CONFIG_CNTL=%08lX\n", st0, cntl);
    say("         MEM_CNTL=%08lX  GEN_TEST_CNTL=%08lX  CRTC_GEN_CNTL=%08lX\n",
        mem, m64in(M64_GEN_TEST), m64in(M64_CRTC_GEN));
    say("         aperture: linear %s at %03lX00000h, VGA aperture %s\n",
        (cntl & 3) == 0 ? "off" : (cntl & 3) == 1 ? "4 MB" : "8 MB",
        (cntl >> 4) & 0xFFF, (cntl & 4) ? "on" : "off");
    return 1;
}

/* ---- Mach8 / Mach32 ---------------------------------------------------- */

static void wait_idle32(void)
{
    word n = 0;
    while ((inpw(EXT_FIFO_STATUS) & 0xFFFF) && --n) ;
    n = 0;
    while ((inpw(GP_STAT) & 0x0200) && --n) ;
}

static int probe_mach32(void)
{
    word t, a, b;
    outpw(SUBSYS_CNTL, 0x9000);     /* reset the engine */
    outpw(SUBSYS_CNTL, 0x5000);     /* enable it */
    outpw(ERR_TERM, 0x5A5A); wait_idle32(); a = inpw(ERR_TERM);
    outpw(ERR_TERM, 0x2525); wait_idle32(); b = inpw(ERR_TERM);
    if (a != 0x5A5A || b != 0x2525) {
        say("8514     no 8514/A registers (ERR_TERM %04X %04X)\n", a, b);
        return 0;
    }
    t = inpw(ROM_ADDR_1);
    outpw(ROM_ADDR_1, 0x5555); wait_idle32(); a = inpw(ROM_ADDR_1);
    outpw(ROM_ADDR_1, 0x2A2A); wait_idle32(); b = inpw(ROM_ADDR_1);
    outpw(ROM_ADDR_1, t);
    if (a != 0x5555 || b != 0x2A2A) {
        say("8514     8514/A registers, but no ATI accelerator\n");
        return 0;
    }
    outpw(DESTX_DIASTP, 0xAAAA); wait_idle32(); a = inpw(READ_SRC_X);
    outpw(DESTX_DIASTP, 0x5555); wait_idle32(); b = inpw(READ_SRC_X);
    t = inpw(CONFIG_STATUS_1);
    if (a == 0x02AA && b == 0x0555) {
        word c2 = inpw(CONFIG_STATUS_2), id = inpw(CHIP_ID);
        static const char *bus[] = { "ISA 16", "EISA", "MCA 16", "MCA 32",
                                     "local 386SX", "local 386DX", "local 486", "PCI" };
        static const char *memt[] = { "DRAM 256Kx4", "VRAM 256Kx4 x8/x16",
                                      "VRAM 256Kx16 short shift", "DRAM 256Kx16",
                                      "graphics DRAM", "enhanced VRAM 256Kx4",
                                      "enhanced VRAM 256Kx16", "reserved" };
        say("chip     Mach32  CHIP_ID=%04X (codes %c%c, class %u, rev %u)\n", id,
            '@' + ((id >> 5) & 0x1F), '@' + (id & 0x1F), (id >> 10) & 3, id >> 12);
        say("         CONFIG_STATUS_1=%04X  CONFIG_STATUS_2=%04X\n", t, c2);
        say("         bus %s, memory %s, RAMDAC type %u, MEM_CFG=%04X MEM_BNDRY=%04X\n",
            bus[(t >> 1) & 7], memt[(t >> 4) & 7], (t >> 9) & 7,
            inpw(MEM_CFG), inpw(MEM_BNDRY));
    } else {
        say("chip     Mach8  (READ_SRC_X %04X %04X)\n", a, b);
        say("         CONFIG_STATUS_1=%04X: %u KiB, %s, %s bus\n", t,
            ((t >> 5) & 3) ? 1024 : 512, (t & 0x10) ? "DRAM" : "VRAM",
            (t & 2) ? "16-bit" : "8-bit");
    }
    return 1;
}

/* ---- VESA -------------------------------------------------------------- */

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
            " A=%04X%s", m, mi.xres, mi.yres, mi.bpp, mi.bpl, mi.attr,
            mi.size, mi.gran, mi.segA, (mi.attr & 1) ? "" : "  (not supported)");
        if (mi.bpp == 16 || mi.bpp == 15)
            say("  %u:%u:%u", mi.rmask, mi.gmask, mi.bmask);
        if ((mi.attr & 0x80) && mi.lfb)
            say("  LFB %08lX", mi.lfb);
        say("\n");
    }
}

/* ---- Mach64 engine test ----------------------------------------------- */

/* GUI registers, byte offsets (regmach64.h); at B000:FC00 + offset */
#define DST_OFF_PITCH    0x100
#define DST_Y_X          0x10C
#define DST_HEIGHT       0x114
#define DST_HEIGHT_WIDTH 0x118
#define DST_BRES_LNTH    0x120
#define DST_BRES_ERR     0x124
#define DST_BRES_INC     0x128
#define DST_BRES_DEC     0x12C
#define DST_CNTL         0x130
#define SRC_OFF_PITCH    0x180
#define SRC_Y_X          0x18C
#define SRC_WIDTH1       0x190
#define SRC_HEIGHT1_WIDTH1 0x198
#define SRC_Y_X_START    0x1A4
#define SRC_HEIGHT2_WIDTH2 0x1B0
#define SRC_CNTL         0x1B4
#define HOST_CNTL        0x240
#define PAT_REG0         0x280
#define PAT_REG1         0x284
#define PAT_CNTL         0x288
#define SC_LEFT_RIGHT    0x2A8
#define SC_TOP_BOTTOM    0x2B4
#define DP_BKGD_CLR      0x2C0
#define DP_FRGD_CLR      0x2C4
#define DP_WRITE_MASK    0x2C8
#define DP_CHAIN_MASK    0x2CC
#define DP_PIX_WIDTH     0x2D0
#define DP_MIX           0x2D4
#define DP_SRC           0x2D8
#define CLR_CMP_CLR      0x300
#define CLR_CMP_MASK     0x304
#define CLR_CMP_CNTL     0x308
#define FIFO_STAT        0x310
#define CONTEXT_MASK     0x320
#define GUI_TRAJ_CNTL    0x330
#define GUI_STAT         0x338
#define BUS_CNTL         0x0A0
#define MM_GEN_TEST_CNTL 0x0D0
#define MM_CRTC_OFF_PITCH 0x014
#define MM_MEM_VGA_WP_SEL 0x0B4
#define MM_MEM_VGA_RP_SEL 0x0B8

#define DST_LAST_PEL     0x20
#define FRGD_SRC_FRGD_CLR 0x100
#define FRGD_SRC_BLIT    0x300
#define MIX_DST          3
#define MIX_SRC          7

/* 32-bit memory access to the register window at BF00:0C00 */
void mmw(word reg, dword val);
#pragma aux mmw = \
    ".386" \
    "push es" \
    "mov cx, 0BF00h" \
    "mov es, cx" \
    "shl ebx, 16" \
    "mov bx, ax" \
    "mov es:[di+0C00h], ebx" \
    "pop es" \
    parm [di] [ax bx] modify [bx cx];   /* ax = low word, bx = high word */
dword mmr(word reg);
#pragma aux mmr = \
    ".386" \
    "push es" \
    "mov cx, 0BF00h" \
    "mov es, cx" \
    "mov eax, es:[di+0C00h]" \
    "mov edx, eax" \
    "shr edx, 16" \
    "pop es" \
    parm [di] value [dx ax] modify [cx];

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

static ModeInfo tm;                     /* the mode under test */
static word cur_bank = 0xFFFF, gran_shift, winseg = 0xA000;
static word pitch, bypp = 1, xres, yres;
static dword idle_timeouts;

static int direct_bank;                 /* set the pages ourselves */
void mmw(word reg, dword val);

static void set_bank(word b)
{
    union REGS r;
    if (b == cur_bank) return;
    cur_bank = b;
    if (direct_bank) {
        /* 64 KiB bank b: 32 KiB page 2b at A0000, 2b+1 at A8000 */
        dword v = (dword) (2 * b) | ((dword) (2 * b + 1) << 16);
        mmw(0x0B4, v);
        mmw(0x0B8, v);
        return;
    }
    r.x.ax = 0x4F05; r.x.bx = 0; r.x.dx = b << gran_shift;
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

static void wait_queue(int v)
{
    dword n = 2000000UL;
    while ((mmr(FIFO_STAT) & 0xFFFF) > (0x8000U >> v))
        if (!--n) { idle_timeouts++; return; }
}

static int wait_idle(void)
{
    dword n = 2000000UL;
    wait_queue(16);
    while (mmr(GUI_STAT) & 1)
        if (!--n) { idle_timeouts++; return 0; }
    return 1;
}

static void eng_fill(word x, word y, word w, word h, word c)
{
    wait_queue(6);
    mmw(DP_FRGD_CLR, c);
    mmw(DP_MIX, ((dword) MIX_SRC << 16) | MIX_DST);
    mmw(DP_SRC, FRGD_SRC_FRGD_CLR);
    mmw(DST_CNTL, 3);
    mmw(DST_Y_X, ((dword) x << 16) | y);
    mmw(DST_HEIGHT_WIDTH, ((dword) w << 16) | h);
}

static void eng_copy(word sx, word sy, word dx, word dy, word w, word h)
{
    word dir = 0;
    if (dx <= sx) dir |= 1; else { sx += w - 1; dx += w - 1; }
    if (dy <= sy) dir |= 2; else { sy += h - 1; dy += h - 1; }
    wait_queue(7);
    mmw(DP_MIX, ((dword) MIX_SRC << 16) | MIX_DST);
    mmw(DP_SRC, FRGD_SRC_BLIT);
    mmw(SRC_Y_X, ((dword) sx << 16) | sy);
    mmw(SRC_WIDTH1, w);
    mmw(DST_CNTL, dir);
    mmw(DST_Y_X, ((dword) dx << 16) | dy);
    mmw(DST_HEIGHT_WIDTH, ((dword) w << 16) | h);
}

/*
 * A line with the Bresenham registers (mach64line.c): error term
 * 2*minor - major, minus one if back (bias 1: when the line runs back
 * along the major axis, as the GEOS DDA steps on d > 0 there), increment
 * 2*minor, decrement 2*(minor - major), all signed (the chip keeps 18
 * bits), and n pixels with DST_LAST_PEL.
 * skip: without the first pixel, the first step is taken here.
 */
static void eng_line(int x1, int y1, int x2, int y2, int skip, int bias,
                     int lnadd, word c)
{
    word cntl = 0;
    int adx, ady, maj, min, back, e, k1, k2, n;

    adx = x2 - x1; if (adx >= 0) cntl |= 1; else adx = -adx;
    ady = y2 - y1; if (ady >= 0) cntl |= 2; else ady = -ady;
    if (adx >= ady) { maj = adx; min = ady; back = !(cntl & 1); }
    else { maj = ady; min = adx; back = !(cntl & 2); cntl |= 4; }
    k1 = 2 * min; k2 = 2 * min - 2 * maj; e = k1 - maj - (bias ? back : 0);
    n = maj + 1;
    if (skip) {
        int sx = (cntl & 1) ? 1 : -1, sy = (cntl & 2) ? 1 : -1;
        if (!maj) return;
        n--;
        if (cntl & 4) y1 += sy; else x1 += sx;
        if (e >= 0) { if (cntl & 4) x1 += sx; else y1 += sy; e += k2; }
        else e += k1;
    }
    wait_queue(9);
    mmw(DP_FRGD_CLR, c);
    mmw(DP_MIX, ((dword) MIX_SRC << 16) | MIX_DST);
    mmw(DP_SRC, FRGD_SRC_FRGD_CLR);
    mmw(DST_Y_X, ((dword) x1 << 16) | (word) y1);
    mmw(DST_CNTL, cntl | DST_LAST_PEL);
    mmw(DST_BRES_ERR, (dword) (long) e);       /* signed, the chip keeps 18 bits */
    mmw(DST_BRES_INC, (dword) (long) k1);
    mmw(DST_BRES_DEC, (dword) (long) k2);
    mmw(DST_BRES_LNTH, n + lnadd);
}

/* the pixels of VidLineDDA (vidcomLine.asm), as in S3PROBE */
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

static int check_rect(word x, word y, word w, word h, word c, const char *what)
{
    word i, j, bad = 0, got = c;
    for (j = 0; j < h; j++)
        for (i = 0; i < w; i++) {
            word v = get_px(x + i, y + j);
            if (v != c) { if (!bad) got = v; bad++; }
        }
    say("%-10s %s", what, bad ? "FAIL" : "ok");
    if (bad) say(" (%u of %lu pixels, first %04X, want %04X)", bad, (dword) w * h, got, c);
    say("\n");
    return bad != 0;
}

static word pat(word x, word y)
{
    word p = ((x * 7 + y * 13) & 0xFF) | 1;
    return bypp == 2 ? (p | (word) ((x * 3 + y * 5) & 0x7F) << 8) : p;
}
#define FILL_COLOR      (bypp == 2 ? 0xA55A : 0x5A)
#define LINE_COLOR      (bypp == 2 ? 0x7C1F : 0x3C)

static word ticks(void) { return *(word far *) MK_FP(0x40, 0x6C); }

/* ATI BIOS mode codes for A002h (FreeBE/AF mach64 driver) */
static word ati_code(word vesa)
{
    static const word t[][2] = {
        { 0x101, 0x12C2 }, { 0x103, 0x6AC2 }, { 0x105, 0x55C2 }, { 0x107, 0x83C2 },
        { 0x110, 0x12C3 }, { 0x111, 0x12C4 }, { 0x113, 0x6AC3 }, { 0x114, 0x6AC4 },
        { 0x116, 0x55C3 }, { 0x117, 0x55C4 }, { 0x119, 0x83C3 }, { 0x11A, 0x83C4 } };
    int i;
    for (i = 0; i < sizeof t / sizeof t[0]; i++) if (t[i][0] == vesa) return t[i][1];
    return 0;
}

static int engine_test(word mode, int atibios)
{
    static const word stdres[][4] = {   /* mode, x, y, bpp */
        { 0x101, 640, 480, 8 }, { 0x103, 800, 600, 8 }, { 0x105, 1024, 768, 8 },
        { 0x107, 1280, 1024, 8 }, { 0x110, 640, 480, 15 }, { 0x111, 640, 480, 16 },
        { 0x113, 800, 600, 15 }, { 0x114, 800, 600, 16 }, { 0x116, 1024, 768, 15 },
        { 0x117, 1024, 768, 16 }, { 0x119, 1280, 1024, 15 }, { 0x11A, 1280, 1024, 16 } };
    union REGS r;
    int fails = 0, vesa_ok, i, k;
    word t0, n, bpp = 0;
    dword cntl0, gr6, pw, chain, st;

    memset(&tm, 0, sizeof tm);
    vesa_ok = vbe_call(0x4F01, 0, mode, &tm) == 0x004F && (tm.attr & 1);
    for (i = 0; i < sizeof stdres / sizeof stdres[0]; i++)
        if (stdres[i][0] == mode) { xres = stdres[i][1]; yres = stdres[i][2]; bpp = stdres[i][3]; }
    if (vesa_ok && (tm.attr & 2)) {
        xres = tm.xres; yres = tm.yres; bpp = tm.bpp;
        if (bpp == 16 && tm.gmask == 5) bpp = 15;
    }
    if (!bpp) { say("mode %03Xh unknown - stop\n", mode); return 1; }
    bypp = bpp == 8 ? 1 : 2;
    gran_shift = 0;
    if (tm.gran && tm.gran <= 64 && !(64 % tm.gran))
        while ((64 >> gran_shift) != tm.gran) gran_shift++;
    winseg = tm.segA ? tm.segA : 0xA000;

    if (vesa_ok && !atibios) {
        if (vbe_call(0x4F02, mode, 0, NULL) != 0x004F) { say("4F02h failed\n"); return 1; }
        say("mode     %03Xh set with VESA: %ux%ux%u\n", mode, xres, yres, bpp);
    } else {
        word code = ati_code(mode);
        if (!code) { say("mode %03Xh: no ATI BIOS code - stop\n", mode); return 1; }
        r.x.ax = 0xA002; r.x.cx = code; int86(0x10, &r, &r);
        if (r.h.ah) { say("A002h with %04X failed (AH %02X)\n", code, r.h.ah); return 1; }
        say("mode     %03Xh set with ATI BIOS A002h code %04X: %ux%ux%u%s\n", mode, code,
            xres, yres, bpp, vesa_ok ? "" : " (VESA refuses it)");
    }

    /* the register window: VGA aperture on, GR06 128K at A0000 */
    cntl0 = m64in(M64_CNTL);
    m64out(M64_CNTL, cntl0 | 4);
    outp(0x3CE, 6); gr6 = inp(0x3CF); outp(0x3CF, (byte) (gr6 & ~0x0C));
    if ((mmr(0x0E0) & 0xFFFF) != (m64in(M64_CHIP_ID) & 0xFFFF)) {
        say("regs     CONFIG_CHIP_ID through B000:FC00 = %08lX, not %08lX - stop\n",
            mmr(0x0E0), m64in(M64_CHIP_ID));
        fails = 1; goto restore;
    }
    pitch = (word) ((mmr(MM_CRTC_OFF_PITCH) >> 22) * 8) * bypp;
    say("regs     ok at B000:FC00 (CONFIG_CNTL %08lX, GR06 was %02lX)\n",
        m64in(M64_CNTL), gr6);
    say("         CRTC_OFF_PITCH=%08lX: %u pixels a line, VESA says %u bytes\n",
        mmr(MM_CRTC_OFF_PITCH), pitch / bypp, tm.bpl);
    if (tm.bpl && tm.bpl != pitch) say("         pitch differs - the CRTC value is used\n");
    say("         WP_SEL=%08lX RP_SEL=%08lX\n", mmr(MM_MEM_VGA_WP_SEL), mmr(MM_MEM_VGA_RP_SEL));
    {   /* what does the VESA bank call write? */
        union REGS r;
        r.x.ax = 0x4F05; r.x.bx = 0; r.x.dx = 1 << gran_shift; int86(0x10, &r, &r);
        say("         after 4F05h bank 1 (AX %04X): WP_SEL=%08lX RP_SEL=%08lX\n",
            r.x.ax, mmr(MM_MEM_VGA_WP_SEL), mmr(MM_MEM_VGA_RP_SEL));
        r.x.ax = 0x4F05; r.x.bx = 0; r.x.dx = 0; int86(0x10, &r, &r);
    }
    direct_bank = 1; cur_bank = 0xFFFF;
    say("         banks from here on through WP_SEL/RP_SEL directly\n");

    /* mach64ResetEngine + mach64InitEnvironment */
    mmw(BUS_CNTL, mmr(BUS_CNTL) | 0x00A00000UL);
    st = mmr(MM_GEN_TEST_CNTL);
    mmw(MM_GEN_TEST_CNTL, st & ~0x100UL);
    mmw(MM_GEN_TEST_CNTL, st | 0x100UL);
    wait_idle();
    pw = bpp == 8 ? 0x00020202UL : bpp == 15 ? 0x00040303UL : 0x00040404UL;
    chain = bpp == 8 ? 0x8080 : bpp == 15 ? 0x4210 : 0x8410;
    mmw(DP_PIX_WIDTH, pw);
    mmw(DP_CHAIN_MASK, chain);
    mmw(CONTEXT_MASK, 0xFFFFFFFFUL);
    mmw(DST_OFF_PITCH, (dword) (pitch / bypp / 8) << 22);
    mmw(SRC_OFF_PITCH, (dword) (pitch / bypp / 8) << 22);
    mmw(DST_Y_X, 0); mmw(DST_HEIGHT, 0);
    mmw(DST_BRES_ERR, 0); mmw(DST_BRES_INC, 0); mmw(DST_BRES_DEC, 0);
    mmw(DST_CNTL, 3);
    wait_queue(16);
    mmw(SRC_Y_X, 0); mmw(SRC_HEIGHT1_WIDTH1, 0); mmw(SRC_Y_X_START, 0);
    mmw(SRC_HEIGHT2_WIDTH2, 0); mmw(SRC_CNTL, 0);
    mmw(HOST_CNTL, mmr(HOST_CNTL) & ~1UL);
    mmw(PAT_REG0, 0); mmw(PAT_REG1, 0); mmw(PAT_CNTL, 0);
    mmw(SC_LEFT_RIGHT, (dword) 0x1FFF << 16);
    mmw(SC_TOP_BOTTOM, (dword) 0x7FFF << 16);
    wait_queue(16);
    mmw(DP_BKGD_CLR, 0); mmw(DP_FRGD_CLR, 1);
    mmw(DP_WRITE_MASK, 0xFFFFFFFFUL);
    mmw(DP_MIX, ((dword) MIX_SRC << 16) | MIX_DST);
    mmw(DP_SRC, FRGD_SRC_FRGD_CLR);
    mmw(CLR_CMP_CLR, 0); mmw(CLR_CMP_MASK, 0xFFFFFFFFUL); mmw(CLR_CMP_CNTL, 0);
    mmw(GUI_TRAJ_CNTL, 3);
    if (!wait_idle()) say("engine   stays busy after the reset\n");
    say("engine   GEN_TEST_CNTL=%08lX DP_PIX_WIDTH=%08lX FIFO_STAT=%08lX GUI_STAT=%08lX\n",
        mmr(MM_GEN_TEST_CNTL), mmr(DP_PIX_WIDTH), mmr(FIFO_STAT), mmr(GUI_STAT));

    /* fill */
    cpu_fill(0, 0, xres, yres, 0);
    eng_fill(13, 7, 101, 37, FILL_COLOR);
    if (!wait_idle()) say("fill     engine stays busy\n");
    fails += check_rect(13, 7, 101, 37, FILL_COLOR, "fill");
    fails += check_rect(13, 44, 101, 1, 0, "fill below");
    fails += check_rect(114, 7, 1, 37, 0, "fill right");
    fails += check_rect(12, 7, 1, 37, 0, "fill left");
    /* a fill across a 64K window boundary (line 64 at 1024 bytes...) */
    eng_fill(0, 60, xres, 12, FILL_COLOR);
    wait_idle();
    fails += check_rect(0, 60, xres, 12, FILL_COLOR, "fill wide");

    /* copies in the four directions */
    {
        static const short d[4][2] = { {5, 3}, {-5, -3}, {7, -2}, {-6, 4} };
        static const char *nm[4] = { "copy +x+y", "copy -x-y", "copy +x-y", "copy -x+y" };
        for (k = 0; k < 4; k++) {
            word x, y, bad = 0, sx = 200, sy = 100;
            word dx = sx + d[k][0], dy = sy + d[k][1];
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

    /* line length: how many pixels does DST_BRES_LNTH = 10 give? */
    {
        int cnt = 0, x;
        cpu_fill(0, 300, 40, 3, 0);
        wait_queue(9);
        mmw(DP_FRGD_CLR, LINE_COLOR);
        mmw(DP_MIX, ((dword) MIX_SRC << 16) | MIX_DST);
        mmw(DP_SRC, FRGD_SRC_FRGD_CLR);
        mmw(DST_Y_X, ((dword) 5 << 16) | 301);
        mmw(DST_CNTL, 3 | DST_LAST_PEL);
        mmw(DST_BRES_ERR, (dword) -10L);
        mmw(DST_BRES_INC, 0);
        mmw(DST_BRES_DEC, (dword) -20L);
        mmw(DST_BRES_LNTH, 10);
        wait_idle();
        for (x = 0; x < 40; x++) if (get_px(x, 301) == LINE_COLOR) cnt++;
        say("lines    DST_BRES_LNTH 10 gives %d pixels%s\n", cnt,
            get_px(5, 301) == LINE_COLOR ? ", from the start point" : ", NOT at the start");
        k = 10 - cnt;           /* added to the length below */
    }

    /* lines in every octant, as S3PROBE: plain and "back" error term */
    {
        static const short v[] = { -50, -37, -20, -1, 0, 1, 20, 37, 50 };
        static const char *rule[2] = { "e = 2m-M (XFree86)", "e = 2m-M-back (GEOS DDA)" };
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
                eng_line(cx, cy, x2, y2, skip, bias, k, LINE_COLOR);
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

    /* speed */
    if (!fails) {
        word w = 256, h = 256;
        dword cpu_f, eng_f, cpu_c, eng_c;
        t0 = ticks(); while (ticks() == t0) ;
        t0 = ticks(); n = 0;
        do { cpu_fill(0, 0, w, h, n); n++; } while ((word) (ticks() - t0) < 18);
        cpu_f = (dword) n * 1820 / 18;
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

restore:
    outp(0x3CE, 6); outp(0x3CF, (byte) gr6);
    m64out(M64_CNTL, cntl0);
    return fails;
}

int main(int argc, char **argv)
{
    byte far *rom = (byte far *) MK_FP(0xC000, 0);
    char date[21];
    int ok = 0, is64 = 0, atibios = 0, listonly = 0, fails = 0, i;
    word mode = 0x105;

    for (i = 1; i < argc; i++) {
        if (!stricmp(argv[i], "/A")) atibios = 1;
        else if (!stricmp(argv[i], "/L")) listonly = 1;
        else mode = (word) strtoul(argv[i], NULL, 16);
    }
    logf = fopen("ATIPROBE.TXT", "w");
    say("ATIPROBE 0.4  mode %03Xh%s%s\n", mode, atibios ? " /A" : "", listonly ? " /L" : "");

    if (_fmemcmp(rom + 0x30, " 761295520", 10)) {
        say("rom      no ATI signature at C000:0030 - stop\n");
        goto done;
    }
    _fmemcpy(date, rom + 0x50, 20); date[20] = 0;
    say("rom      ATI board \"%c%c\", ASIC '%c', flags %02X %02X, BIOS %u.%u,"
        " \"%s\"\n", rom[0x40], rom[0x41], rom[0x43], rom[0x42], rom[0x44],
        rom[0x4C], rom[0x4D], date);

    ok = is64 = probe_mach64();
    if (!ok) ok = probe_mach32();
    if (!ok) say("chip     no Mach64, Mach32 or Mach8 found\n");

    memcpy(vbeinfo, "VBE2", 4);
    if (vbe_call(0x4F00, 0, 0, vbeinfo) != 0x004F || memcmp(vbeinfo, "VESA", 4))
        say("vesa     no VESA BIOS (4F00h)\n");
    else
        list_modes();

    if (is64 && !listonly) {
        fails = engine_test(mode, atibios);
        { union REGS r; r.x.ax = 0x0003; int86(0x10, &r, &r); }
    }

done:
    if (logf) fclose(logf);
    fputs(out, stdout);
    return fails ? 1 : 0;
}
