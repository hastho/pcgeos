rem Batch file to make .goc resource files for the ftpc installer.
rem
rem On the modern Linux SDK, use the bin/segment2 tool instead of
rem the historical segment2.exe.  Run from Appl/Installers/ftpinst
rem with the NC geodes built in the Installed tree:
rem
rem   segment2 <Installed>/Appl/Breadbox/ftpc/ftpc.geo A
rem   segment2 Release/FTPHELP.000 B
rem   segment2 <Installed>/Library/Breadbox/ftplib/ftplib.geo C
rem   segment2 <Installed>/Library/Breadbox/flllib/flllib.geo D
rem   segment2 <Installed>/Library/Breadbox/sitelist/sitelist.geo E
rem   segment2 <Installed>/Library/AnsiC/ansic.geo F
rem   segment2 <Installed>/Library/Math/math.geo G
rem   segment2 <Installed>/Library/Math/Compiler/WatcomC/watcomc.geo H
rem
rem The block size must stay in sync with BLOCK_SIZE in install.goc
rem (default 4000 bytes).
