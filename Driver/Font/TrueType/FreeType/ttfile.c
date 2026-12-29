/*******************************************************************
 *
 *  ttfile.c (extended version)                                 2.1
 *
 *    File I/O Component (body).
 *
 *  Copyright 1996-1999 by
 *  David Turner, Robert Wilhelm, and Werner Lemberg
 *
 *  This file is part of the FreeType project, and may only be used
 *  modified and distributed under the terms of the FreeType project
 *  license, LICENSE.TXT.  By continuing to use, modify, or distribute
 *  this file you indicate that you have read the license and
 *  understand and accept it fully.
 *
 *  NOTES:
 *
 *   This implementation relies on the ANSI libc.  You may wish to
 *   modify it to get rid of libc and go straight to the your
 *   platform's stream routines.
 *
 *   The same source code can be used for thread-safe and re-entrant
 *   builds of the library.
 *
 ******************************************************************/

#include "ttconfig.h"

#include <stdio.h>
#include <string.h>

#ifdef HAVE_UNISTD_H
#include <unistd.h>
#endif

#include "freetype.h"
#include "tttypes.h"
#include "ttengine.h"
#include "ttmemory.h"
#include "ttfile.h"     /* our prototypes */


/* For now, we don't define additional error messages in the core library */
/* to report open-on demand errors. Define these error as standard ones   */


  /* This definition is mandatory for each file component! */
  EXPORT_FUNC
  const TFileFrame  TT_Null_FileFrame = { NULL, 0, FALSE };

/* It has proven useful to do some bounds checks during development phase. */
/* They should probably be undefined for speed reasons in a later release. */

#if DEBUG_FILE
#define CHECK_FRAME( frame, n )                          \
  do {                                                   \
    if ( frame.cursor + n > frame.address + frame.size ) \
      Panic( "Frame boundary error!\n" );                \
  } while ( 0 )
#else
#define CHECK_FRAME( frame, n )  /* nothing */
#endif

  /* Because a stream can be flushed, i.e. its file handle can be      */
  /* closed to save system resources, we must keep the stream's file   */
  /* pathname to be able to re-open it on demand when it is flushed    */

  struct  TStream_Rec_;
  typedef struct TStream_Rec_  TStream_Rec;
  typedef TStream_Rec*         PStream_Rec;

  /* The stream reads the file in aligned pieces of STREAM_BUF_SIZE    */
  /* bytes and keeps its own position.  A glyph needs many small reads  */
  /* and seeks; each one would otherwise be a DOS call, and a disk      */
  /* access when DOS does not have the sector.  A frame that fits into  */
  /* the buffer points into it and needs no memory block.               */

#define STREAM_BUF_SIZE   2048
#define STREAM_BUF_ALIGN  512

  struct  TStream_Rec_
  {
    FileHandle  file;                    /* file handle                      */
    Long        size;                    /* stream size in file              */
    Long        pos;                     /* current position in the stream   */
    Long        bufStart;                /* file position of buf[0]          */
    UShort      bufLen;                  /* valid bytes in buf               */
    Byte        buf[STREAM_BUF_SIZE];
  };

  /* We support embedded TrueType files by allowing them to be       */
  /* inside any file, at any location, hence the 'base' argument.    */
  /* Note however that the current implementation does not allow you */
  /* to specify a 'base' index when opening a file.                  */
  /* (will come later)                                               */
  /* I still don't know if this will turn out useful ??   - DavidT   */

#define STREAM2REC( x )  ( (TStream_Rec*)HANDLE_Val( x ) )



  /*******************************************************************/
  /*******************************************************************/
  /*******************************************************************/
  /********                                                   ********/
  /********  R E E N T R A N T   I M P L E M E N T A T I O N  ********/
  /********                                                   ********/
  /*******************************************************************/
  /*******************************************************************/
  /*******************************************************************/

#define CUR_Stream   STREAM2REC( stream )    /* re-entrant macros */
#define CUR_Frame    (*frame)

#define STREAM_VARS  stream,
#define STREAM_VAR   stream


  /* Read the aligned piece of the file that holds position pos into  */
  /* the buffer.  Returns FALSE if the file cannot be read.             */

  static Bool  Stream_Fill( PStream_Rec  rec, Long  pos )
  {
    Long    start = pos & ~(Long)( STREAM_BUF_ALIGN - 1 );
    Long    rest  = rec->size - start;
    UShort  len   = ( rest < STREAM_BUF_SIZE ) ? (UShort)rest : STREAM_BUF_SIZE;


    rec->bufLen = 0;
    FilePos( rec->file, start, FILE_POS_START );
    if ( FileRead( rec->file, rec->buf, len, FALSE ) != len )
      return FALSE;

    rec->bufStart = start;
    rec->bufLen   = len;
    return TRUE;
  }


  /* Let the frame point into the buffer, if the size bytes at the     */
  /* current position fit into it.  Returns TRUE if it does.            */

  static Bool  Stream_Borrow( PStream_Rec  rec, TFileFrame*  frame, Short  size )
  {
    Long  offset = rec->pos - rec->bufStart;


    if ( size <= 0 || size > STREAM_BUF_SIZE - STREAM_BUF_ALIGN )
      return FALSE;

    if ( offset < 0 || offset + size > rec->bufLen )
    {
      if ( !Stream_Fill( rec, rec->pos ) )
        return FALSE;
      offset = rec->pos - rec->bufStart;
      if ( offset + size > rec->bufLen )
        return FALSE;
    }

    frame->address  = rec->buf + (UShort)offset;
    frame->cursor   = frame->address;
    frame->borrowed = TRUE;
    rec->pos       += size;
    return TRUE;
  }




/*******************************************************************
 *
 *  Function    :  TT_Access_Frame
 *
 *  Description :  Notifies the component that we're going to read
 *                 'size' bytes from the current file position.
 *                 This function should load/cache/map these bytes
 *                 so that they will be addressed by the GET_xxx
 *                 functions easily.
 *
 *  Input  :  size   number of bytes to access.
 *
 *  Output :  SUCCESS on success. FAILURE on error.
 *
 *  Notes:    The function fails if the byte range is not within the
 *            the file, or if there is not enough memory to cache
 *            the bytes properly (which usually means that `size' is
 *            too big in both cases).
 *
 ******************************************************************/

  EXPORT_FUNC
  TT_Error  TT_Access_Frame( STREAM_ARGS FRAME_ARGS Short  size )
  {
    TT_Error  error;


    if ( CUR_Frame.address != NULL )
      return TT_Err_Nested_Frame_Access;

    if ( Stream_Borrow( CUR_Stream, frame, size ) )
      return TT_Err_Ok;

    if ( ALLOC( CUR_Frame.address, size ) )
      return error;

    error = TT_Read_File( STREAM_VARS (void*)CUR_Frame.address, size );
    if ( error )
    {
      FREE( CUR_Frame.address );
    }

    CUR_Frame.cursor = CUR_Frame.address;
    return error;
  } 


/*******************************************************************
 *
 *  Function    :  TT_Check_And_Access_Frame
 *
 *  Description :  Notifies the component that we're going to read
 *                 `size' bytes from the current file position.
 *                 This function should load/cache/map these bytes
 *                 so that they will be addressed by the GET_xxx
 *                 functions easily.
 *
 *  Input  :  size   number of bytes to access.
 *
 *  Output :  SUCCESS on success. FAILURE on error.
 *
 *  Notes:    The function truncates `size' if the byte range is not
 *            within the file.
 *
 *            It will fail if there is not enough memory to cache
 *            the bytes properly (which usually means that `size' is
 *            too big).
 *
 *            It will fail if you make two consecutive calls
 *            to TT_Access_Frame(), without a TT_Forget_Frame() between
 *            them.
 *
 *            The only difference with TT_Access_Frame() is that we
 *            check that the frame is within the current file.  We
 *            otherwise truncate it.
 *
 ******************************************************************/

  EXPORT_FUNC
  TT_Error  TT_Check_And_Access_Frame( STREAM_ARGS FRAME_ARGS Short  size )
  {
    TT_Error  error;
    Long      readBytes;


    if ( CUR_Frame.address != NULL )
      return TT_Err_Nested_Frame_Access;

    readBytes = CUR_Stream->size - CUR_Stream->pos;
    if ( size > readBytes )
      size = readBytes;

    if ( Stream_Borrow( CUR_Stream, frame, size ) )
      return TT_Err_Ok;

    if ( ALLOC( CUR_Frame.address, size ) )
      return error;

    error = TT_Read_File( STREAM_VARS (void*)CUR_Frame.address, size );
    if ( error )
    {
      FREE( CUR_Frame.address );
    }

    CUR_Frame.cursor = CUR_Frame.address;
    return error;
  }


/*******************************************************************
 *
 *  Function    :  TT_Forget_Frame
 *
 *  Description :  Releases a cached frame after reading.
 *
 *  Input  :  None
 *
 *  Output :  SUCCESS on success.  FAILURE on error.
 *
 ******************************************************************/

  EXPORT_FUNC
  TT_Error  TT_Forget_Frame( FRAME_ARG )
  {
    if ( CUR_Frame.address == NULL )
      return TT_Err_Nested_Frame_Access;

    if ( CUR_Frame.borrowed )
    {
      CUR_Frame.address  = NULL;
      CUR_Frame.borrowed = FALSE;
    }
    else
      FREE( CUR_Frame.address );
    CUR_Frame.cursor = NULL;

    return TT_Err_Ok;
  }


  /*******************************************************************/
  /*******************************************************************/
  /*******************************************************************/
  /***********                                             ***********/
  /***********  C O M M O N   I M P L E M E N T A T I O N  ***********/
  /***********                                             ***********/
  /*******************************************************************/
  /*******************************************************************/
  /*******************************************************************/


/*******************************************************************
 *
 *  Function    :  TT_Open_Stream
 *
 *  Description :  Opens the font file and saves the total file size.
 *
 *  Input  :  error          address of stream's error variable
 *                           (re-entrant build only)
 *            filepathname   pathname of the file to open
 *            stream         address of target TT_Stream structure
 *
 *  Output :  SUCCESS on sucess, FAILURE on error.
 *            The target stream is set to -1 in case of failure.
 *
 ******************************************************************/

LOCAL_FUNC
TT_Error TT_Open_Stream( const FileHandle file,
                               TT_Stream* stream )
{
  TT_Error     error;
  PStream_Rec  stream_rec;

  CHECK_FILE( file );

  if ( ALLOC( *stream, sizeof ( TStream_Rec ) ) )
    return error;

  stream_rec = STREAM2REC( *stream );

  stream_rec->file = file;

  if ( !stream_rec->file )
  {
    error = TT_Err_Could_Not_Open_File;
    goto Fail;
  }

  stream_rec->size     = FileSize( file );
  stream_rec->pos      = 0;
  stream_rec->bufStart = 0;
  stream_rec->bufLen   = 0;

#ifndef TT_CONFIG_OPTION_THREAD_SAFE
  CUR_Stream = stream_rec;
#endif

  return TT_Err_Ok;

Fail:
  FREE( stream_rec );
  return error;
}

/*******************************************************************
 *
 *  Function    : TT_Close_Stream
 *
 *  Description : Closes a stream.
 *
 *  Input  :  stream         address of target TT_Stream structure
 *
 *  Output :  void.
 *
 ******************************************************************/

  LOCAL_FUNC
  void  TT_Close_Stream( TT_Stream*  stream )
  {
    PStream_Rec  rec = STREAM2REC( *stream );


    FREE( rec );

    HANDLE_Set( *stream, NULL );
  }


/*******************************************************************
 *
 *  Function    : TT_Seek_File
 *
 *  Description : Seeks the file cursor to a different position.
 *
 *  Input  :  position     new position in file
 *
 *  Output :  SUCCESS on success.  FAILURE if out of range.
 *
 ******************************************************************/

  EXPORT_FUNC
  TT_Error  TT_Seek_File( STREAM_ARGS Long  position )
  {
    if ( position < 0 || position > CUR_Stream->size )
      return TT_Err_Invalid_File_Offset;

    CUR_Stream->pos = position;
    return TT_Err_Ok;
  }



  EXPORT_FUNC
  TT_Error  TT_Skip_File( STREAM_ARGS Long  distance )
  {
    return TT_Seek_File( STREAM_VARS CUR_Stream->pos + distance );
  }



  EXPORT_FUNC
  TT_Error  TT_Read_File( STREAM_ARGS void*  buffer, Short  count )
  {
    PStream_Rec  rec = CUR_Stream;
    Byte*        dest = (Byte*)buffer;
    Long         offset;
    UShort       chunk;


    if ( count < 0 || rec->pos + count > rec->size )
      return TT_Err_Invalid_File_Read;

    while ( count > 0 )
    {
      offset = rec->pos - rec->bufStart;
      if ( offset >= 0 && offset < rec->bufLen )
      {
        /* the next bytes are in the buffer */
        chunk = rec->bufLen - (UShort)offset;
        if ( chunk > count )
          chunk = count;
        memcpy( dest, rec->buf + (UShort)offset, chunk );
      }
      else if ( count >= STREAM_BUF_SIZE )
      {
        /* a big read goes directly into the caller's buffer */
        chunk = count;
        FilePos( rec->file, rec->pos, FILE_POS_START );
        if ( FileRead( rec->file, dest, chunk, FALSE ) != chunk )
          return TT_Err_Invalid_File_Read;
      }
      else
      {
        if ( !Stream_Fill( rec, rec->pos ) )
          return TT_Err_Invalid_File_Read;
        continue;
      }
      dest     += chunk;
      rec->pos += chunk;
      count    -= chunk;
    }

    return TT_Err_Ok;
  }



  EXPORT_FUNC
  TT_Error  TT_Read_At_File( STREAM_ARGS Long   position,
                                         void*  buffer,
                                         Short  count )
  {
    TT_Error  error;


    if ( ( error = TT_Seek_File( STREAM_VARS position ) ) != TT_Err_Ok )
      return error;

    return TT_Read_File( STREAM_VARS buffer, count );
  }



  EXPORT_FUNC
  Long  TT_File_Pos( STREAM_ARG )
  {
    return CUR_Stream->pos;
  }


/* END */
