#include <geos.h>

unsigned long swapEndian(unsigned long val);
byte _pascal paethPredictor(byte a, byte b, byte c);
int abs(int x);

/* png386.asm has the inner loops in 386 assembler; they
   give the same results as the C code */
#ifdef __WATCOMC__
#define PNG_386_ASM
void _pascal png_unfilter_386(byte *row, byte *previous, word pixelSize, word size, word filter);
#endif
