/***********************************************************************
 * PROJECT:	Image Bench
 * FILE:	imgbench.h
 *
 * The JPEG decoders.  Each one has its own source file, because the
 * header files of the two libraries cannot be used together.
 ***********************************************************************/
#ifndef _IMGBENCH_H_
#define _IMGBENCH_H_

/* ways to decode with IJGJPEG */
#define IJ_RGB		0	/* 24 bits, as for a true color display */
#define IJ_DITHER	1	/* 216 colors, as for a 256 color display */

/* Decode the JPEG file fh once.  With sum != 0 add the pixels to the
 * checksum.  TRUE if the picture is complete. */
extern Boolean DecodeIJ(FileHandle fh, word mode, dword *sum);
extern Boolean DecodeFJ(FileHandle fh, dword *sum);

extern void Checksum(dword *sum, const byte *p, word size);

#endif
