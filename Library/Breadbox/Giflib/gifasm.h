#ifndef __GIFASM_H
#define __GIFASM_H

/* The inner loops of the import, in ASMTOOLS/asmtoolsManager.asm */

/* GifLzw in the assembler file; codes there are offsets, code * 4 */
typedef struct
{
	byte	*GL_in;			/* next byte of the codes */
	word	GL_inLeft;		/* number of bytes there */
	dword	GL_bitBuf;
	word	GL_bitCount;
	byte	*GL_table;		/* GIF_LZW_TABLE_SIZE bytes, offset 0 */
	byte	*GL_out;		/* next pixel, one byte each */
	word	GL_outLeft;		/* pixels until the end of the line */
	word	GL_pending;		/* rest of a string: offset, size */
	word	GL_pendingSize;
	word	GL_clear;		/* clear code */
	word	GL_free;		/* next new code; 0 = after clear */
	word	GL_max;			/* longer codes from here */
	word	GL_old;			/* last code */
	word	GL_codeMask;
	byte	GL_codeSize;		/* number of bits of a code */
	byte	GL_initSize;		/* the same after clear */
	byte	GL_firstPixel;		/* of the last string */
	byte	GL_pixelMask;
} gifLzw;

/* an entry of 4 bytes for each code, and the longest string */
#define GIF_LZW_TABLE_SIZE	(4096 * 4 + 4096)

/* results of gifLzwDecode */
#define GLR_LINE	0	/* GL_outLeft = 0 */
#define GLR_INPUT	1	/* GL_inLeft = 0, more needed */
#define GLR_END		2	/* end code */

extern word _pascal gifLzwDecode(gifLzw *lzw);

/* These read one byte for each pixel. */
extern void _pascal gifPackNibbles(const byte *src, byte *dst, word count);
extern void _pascal gifPackMono(const byte *src, byte *dst, word count,
				word invert);	/* invert: 0 or 0xff */
extern void _pascal gifPackMask(const byte *src, byte *dst, word count,
				word transparent);

#endif /* __GIFASM_H */
