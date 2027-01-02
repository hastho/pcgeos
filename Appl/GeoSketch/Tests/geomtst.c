/*
 * geomtst.c: host test of Geom/cadgeom.goc, see geom.sh. CadMulDiv here is the
 * reference for the assembler routine, the kernel routines are models with the
 * same rounding.
 * AUTHOR: OpenCode/Thomas Hass, AI-generated (Claude)
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <stdint.h>

#define _pascal
typedef int32_t sdword;
typedef uint32_t dword;
typedef uint16_t word;
typedef int Boolean;
#define TRUE 1
#define FALSE 0
typedef struct { word DWF_frac; sdword DWF_int; } DWFixed;
typedef struct { DWFixed PDF_x; DWFixed PDF_y; } PointDWFixed;
#define MakeWWFixed(a) ((dword) ((a) * 65536L))
#define max(a, b) ((a) > (b) ? (a) : (b))
#include "cadgeom.h"
#include "cadcurve.h"

sdword CadMulDiv(sdword a, sdword b, sdword divisor)
{
    long double value;

    if (!divisor) {
        return 0x7fffffff;
    }
    value = (long double) a * b / divisor;
    if (fabsl(value) >= 0x7fffffff) {
        return (value < 0) ? -0x7fffffff : 0x7fffffff;  /* as the assembler */
    }
    return (sdword) (value < 0 ? ceill(value - 0.5L) : floorl(value + 0.5L));
}

static dword GrMulWWFixed(dword a, dword b)
{
    return (dword) (((int64_t) (sdword) a * (sdword) b) >> 16);
}

/* The kernel has an error of up to 1/50000, see CHANGELOG */
static dword GrSqrRootWWFixed(dword a)
{
    return (dword) (sqrt((double) a * 65536) * 1.00002);
}

/* Input/cadpoint.goc has the real one, tested in units.sh */
static void CadPointGetDirection(sdword angle, CadVector *unitP)
{
    double a = angle * M_PI / 1800000;

    unitP->CV_x = (sdword) floor(cos(a) * CAD_UNIT_ONE + 0.5);
    unitP->CV_y = (sdword) floor(-sin(a) * CAD_UNIT_ONE + 0.5);
}
