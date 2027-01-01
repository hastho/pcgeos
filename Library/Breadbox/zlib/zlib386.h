/* zlib386.h -- assembler versions of the inner loops of inflate
 *
 * The routines are in zlib386.asm.  They give the same
 * results as the C code, which is compiled if ZLIB_386_ASM is not defined.
 */

#ifdef __WATCOMC__
#define ZLIB_386_ASM
#endif

#ifdef ZLIB_386_ASM

/* InflateFastState in the assembler file */
typedef struct {
  Bytef *in;            /* next byte of the input */
  uInt in_limit;        /* last offset where a new code may begin */
  Bytef *out;           /* next byte in the window */
  uInt out_limit;       /* last offset where a new code may begin */
  uLong bitb;           /* bit buffer */
  uInt bitk;            /* bits in bit buffer */
  uInt window;          /* offsets of the window */
  uInt end;
  uInt table_seg;       /* segment of both tables */
  uInt tl;              /* offsets and index masks of the tables */
  uInt td;
  uInt ml;
  uInt md;
} inflate_fast_state;

/* results of inflate_fast_386 */
#define IFR_MORE         0      /* not enough input or output space */
#define IFR_END          1      /* end of block */
#define IFR_BAD_CODE     2
#define IFR_BAD_DISTANCE 3

extern uInt _pascal inflate_fast_386(inflate_fast_state *state);
extern uLong _pascal adler32_386(uLong adler, const Bytef *buf, uInt len);

#define PTR_SEG(p)  ((uInt) ((uLong) (p) >> 16))
#define PTR_OFF(p)  ((uInt) (uLong) (p))

#endif /* ZLIB_386_ASM */
