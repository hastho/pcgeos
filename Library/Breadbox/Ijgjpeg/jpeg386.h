/*
 * jpeg386.h
 *
 * Assembler versions of the inner loops of the decoder, and macros for the
 * 32-bit bit buffer.  The routines are in ASMTOOLS/jpeg386.asm.  They give
 * the same results as the C code, which is compiled if JPEG_386_ASM is not
 * defined.
 */

#ifdef __WATCOMC__
#define JPEG_386_ASM
#endif

#ifdef JPEG_386_ASM

/* The assembler code has constants for these offsets and sizes: a wrong one
 * makes the size of an array negative.
 */
#define CHECK_386(name, cond)	typedef char check386_##name[(cond) ? 1 : -1]
#define OFFSET_386(type, field)	((word) &(((type *) 0)->field))

EXTERN(void) jpeg_ycc_rgb_row JPP((JSAMPROW y, JSAMPROW cb, JSAMPROW cr,
		JSAMPROW out, JDIMENSION width, word table_seg));
/* the same with half as many cb and cr samples */
EXTERN(void) jpeg_ycc_rgb_row2 JPP((JSAMPROW y, JSAMPROW cb, JSAMPROW cr,
		JSAMPROW out, JDIMENSION width, word table_seg));
/* These make 2 * width samples. */
EXTERN(void) jpeg_fancy_h2v2_row JPP((JSAMPROW near_row, JSAMPROW far_row,
		JSAMPROW out, JDIMENSION width));
EXTERN(void) jpeg_fancy_h2v1_row JPP((JSAMPROW in, JSAMPROW out,
		JDIMENSION width));
EXTERN(void) jpeg_double_row JPP((JSAMPROW in, JSAMPROW out,
		JDIMENSION width));

/* one component of a line; the table is in jquant1.c */
EXTERN(void) jpeg_fs_dither_row JPP((JSAMPROW in, JSAMPROW out,
		INT16 * errors, word table_seg, JDIMENSION width, int in_step));

/* A block of SIZEOF(type) + 15 bytes, and the first paragraph in it */
#define PARA_SEG(mem)	((word) ((dword) (mem) >> 16) + \
			 (((word) (dword) (mem) + 15) >> 4))

/* jdcolor.c: the order of the fields that the assembler code expects */
#define YCC_TABLE_OK_386 \
	(OFFSET_386(ycc_table, cr_r) == 0) && \
	(OFFSET_386(ycc_table, cr_g_low) == 512) && \
	(OFFSET_386(ycc_table, cr_g_high) == 1024) && \
	(OFFSET_386(ycc_table, cb_b) == 1536) && \
	(OFFSET_386(ycc_table, cb_g_low) == 2048) && \
	(OFFSET_386(ycc_table, cb_g_high) == 2560) && \
	(OFFSET_386(ycc_table, limit) == 3072)

/* jdcolor.c: make the table for jpeg_ycc_rgb_row, return its segment */
EXTERN(word) jpeg_make_ycc_table JPP((j_decompress_ptr cinfo));

#endif /* JPEG_386_ASM */
