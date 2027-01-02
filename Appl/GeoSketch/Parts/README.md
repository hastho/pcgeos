# Part libraries of GeoSketch

A part library is a scrapbook file. The system program Scrapbook makes and changes it, and Insert Part in the Draw menu of GeoSketch uses it. There is no own file format.

Written by AI (Claude), not yet reviewed by a person. All parts are own drawings from common sizes.

## Files

- DOORS_AN.000: Doors and Windows, 1:50, 13 parts
- FURNITUR.000: Furniture, 1:50, 15 parts
- KITCHEN_.000: Kitchen and Bath, 1:25, 11 parts
- GARDEN.000: Garden, 1:100, 11 parts
- ELECTRIC.000: Electrical Symbols, size on paper, 14 parts
- DRAWING_.000: Drawing Symbols, size on paper, 10 parts
- mkparts.py: draws all parts, as DXF files
- chkparts.py: compares the names, the sizes and the notes of the libraries with the lists of mkparts.py

## Install

Copy the .000 files into a folder with the name Parts in the Document folder. Insert Part opens this folder. Without it, the dialog opens the Document folder.

## Make a library

1. Draw the part in GeoSketch, select it and use Group and Copy.
2. Open Scrapbook, make a new scrapbook, use Paste, and type a name for the page. 31 characters are possible.
3. Use Edit Document Notes in the submenu Other of the File menu. Write the scale of the drawing, for example "My parts, 1:50". Then GeoSketch keeps the real size of the parts in a drawing with another scale.
4. Without a scale in the notes, the parts keep their size on paper. This is correct for symbols.
5. Save it in the folder Parts.

## Make these files again

1. python3 mkparts.py FOLDER writes PARTS1.DXF to PARTS6.DXF and a list with the name and the window of each part.
2. Import each DXF file into an empty drawing. The scale must be the scale in the list above.
3. Group each part, and paste it into Scrapbook as above. Paste puts a new page before the current page, thus start with the last part.
4. python3 chkparts.py FOLDER *.000 must show 0 errors.
