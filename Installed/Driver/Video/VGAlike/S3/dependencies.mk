s3Manager.obj \
s3Manager.eobj: vidcomGeode.def geos.def heap.def geode.def resource.def \
                ec.def driver.def lmem.def Internal/semInt.def \
                graphics.def fontID.def font.def color.def win.def \
                char.def localize.def sllang.def system.def \
                Internal/heapInt.def sysstats.def Internal/gstate.def \
                Internal/tmatrix.def Internal/fontDr.def file.def \
                Internal/window.def Internal/interrup.def \
                Internal/threadIn.def Internal/videoDr.def hugearr.def \
                initfile.def s3Constant.def vga8Constant.def \
                vidcomConstant.def vga8Macro.def vidcomMacro.def \
                vga8DevInfo.asm vidcomTables.asm vga8Tables.asm \
                vidcomVariable.def s3Variable.def vga8Variable.def \
                vga8StringTab.asm vidcomEntry.asm vidcomOutput.asm \
                vidcomChars.asm vidcomFont.asm vga8Under.asm \
                vidcomUtils.asm vidcomRegion.asm vidcomXOR.asm \
                vidcomInfo.asm vidcomEscape.asm vidcomPalette.asm \
                vga8Output.asm vga8GenChar.asm vga8Utils.asm \
                vga8Chars.asm vga8Pointer.asm s3HW.asm s3Pointer.asm \
                s3Engine.asm vga8EscTab.asm vga8Palette.asm \
                vga8Dither.asm vidcomPolygon.asm vidcomLine.asm \
                vidcomPutLine.asm vidcomRaster.asm vga8Raster.asm \
                vga8Admin.asm s3Admin.asm vidcomExclBounds.asm

s3EC.geo s3.geo : geos.ldf 