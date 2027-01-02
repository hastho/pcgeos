#ifndef __IMPLIB_H
#define __IMPLIB_H

/*
 * Libraries for rare formats are only loaded while they are needed, because
 * their fixed memory is conventional memory (below 640K), which is short on
 * many machines.
 */

/* major and minor protocol of the libraries that these sources fit */
#define WEBPLIB_PROTO_MAJOR	1
#define WEBPLIB_PROTO_MINOR	0
#define SVGLIB_PROTO_MAJOR	1
#define SVGLIB_PROTO_MINOR	0

/* DOS names of the files in SYSTEM.  Names of EC versions are cut to 8
 * characters there. */
#if ERROR_CHECK
#define WEBPLIB_NAME		"webplibe.geo"
#define SVGLIB_NAME		"svglibec.geo"
#else
#define WEBPLIB_NAME		"webplib.geo"
#define SVGLIB_NAME		"svglib.geo"
#endif

/* Load a library from SYSTEM; NullHandle if that fails.  GeodeFreeLibrary
 * frees it. */
extern GeodeHandle _pascal ImpUseLibrary(const char *name, word protoMajor,
                                         word protoMinor);

#endif
