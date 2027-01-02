# GeoSketch - Design

Status: sections 1 to 13 approved on 2027-01-01, step 0 (skeleton) is done. Section 0 was approved on 2027-01-01. Its speed test and the first cross-hair are done, the results are in 0.10. Decision on 2027-01-01: GrObj stays. The mode with thin lines is done, see 0.11.

Author: Thomas Hass. AI use for this document: AI-generated (Claude), to be reviewed by the author.

Each statement about the system was read in the source tree. Nothing in this document was tested at run time, except the build test in section 12. Statements that need a run-time test are in section 10.


## 0. Goal, revision 2 (approved 2027-01-01)

This section replaces the order of the steps in section 8. Sections 1 to 7 stay valid if this section does not say something different.

### 0.1 Goal

- A CAD application for real work, fast enough on PCs of the 1990s and 2000s with an accelerated video driver (GeoAccelerator Pack).
- This is not a replacement for GeoCAD by Wilfried Konczynski. We want to give our results to Wilfried. The low speed of the hardware is one reason why that program did not grow.
- First come the functions that need speed: cross-hair from ruler to ruler, pan, zoom. Dimensions, trim and DXF come later.
- Secondary goal: one core for related programs, for example home planner and garden planner. The special parts are plug-ins. See 0.8.

### 0.2 What this means for the structure

Each result must be usable without our application:

- Changes in the kernel, the ruler library, GrObj and the video drivers go upstream as separate branches. Every GEOS program gets them.
- Cross-hair, fast pan and zoom, and object snap become a library without knowledge of our document format. Our application is only the test program for it.
- We do not choose the interface alone. It depends on the program of Wilfried. Version 1.1 uses GrObj, as we do (see 0.9). We do not know the state of the newer versions.

### 0.3 What the video driver can do

Measured on a real 386DX-25 with a SPEA Mercury (S3 86C928), 1024x768, 256 colors. Source: s3.dox, section 8.7, in the branch feature/accelerator-pack.

- GeoTach word processing, mostly scroll: 21.25 s without the engine, 6.45 s with the engine.
- GeoTach CAD, mostly redraw and zoom of 400 objects: 32.88 s without the engine, 31.40 s with the engine.

Thus the engine makes pan fast, but it does almost nothing for zoom and redraw. Our reading, not yet profiled: the time goes into the kernel (coordinates, curves, wide lines, text), not into the pixels.

Also from the drivers:

- The engine draws only thin lines of 1 pixel. A 1-point line at 150 % zoom or more is a polygon for the kernel.
- In 256 colors the CPU draws inverted pixels. In 64K colors the engine can do it. This is important for the cross-hair.

### 0.4 Cross-hair from ruler to ruler

Two lines through the pointer, over the full drawing area, up to both rulers. The rulers already show the pointer position (VRA_SHOW_MOUSE).

- Method A: the application draws two inverted lines for each pointer event. Simple, and correct at the edges of the window. Risk: it is late when the application is busy.
- Method B: the video driver draws it. The driver already moves an inverted region with the pointer, without the application (ImStartMoveResize, VidCom/vidcomXOR.asm). Risks: the routine has no C interface, it is made for a drag with a pressed button, and we did not find a clip to the drawing window. Probably the driver and the kernel need a change.

Proposal: build A, measure it, and do B only if A is too slow. The cross-hair follows the pointer. A separate mark shows the snap point.

### 0.5 Pan and zoom

- Pan: the view copies the visible part with the engine, and only the new strip is drawn. GrObj tests all objects for each strip. For large drawings we need an index of the objects by area.
- Zoom: a full redraw. Ways to make it faster: thin lines on the screen for all widths (switch, print is not changed), no text below a readable size, skip of objects smaller than one pixel, no grid when it is too dense.
- A new pan or zoom must stop a redraw that still runs.
- Input: pan with a held button or key, zoom at the pointer with the wheel.
- Object snap tested all objects for each pointer event. It now has an index (0.12).
- Work that already exists and helps: feature/fat-line-speed (wide lines and fixed point arithmetic in the kernel).

### 0.6 First step: measure, then decide

The layers as GrObj styles, the document and the tools of step 0 work. We do not know if GrObj is fast enough for CAD. Step 1 answers this before we add functions:

1. Test drawings with 100, 500 and 2000 objects.
2. Time of: pan by a small step, pan by a page, zoom, and the snap search. Each with the engine on and off.
3. The same pictures drawn without GrObj, as in the CAD test of GeoTach. The difference is the cost of GrObj.
4. Cross-hair with method A: time for each move in 256 and 64K colors.

86Box gives engine commands no time. Real numbers need the real PC.

Decision after step 1: if GrObj is too slow, keep GrObj for edit, and draw the picture from a compact display list. If this is also too slow, a CAD object format of our own is necessary. This would change sections 3.1 and 4.

Cross-hair, thin lines and snap index are done. The order of the next steps is in section 8.

### 0.7 Questions

1. Contact with Wilfried before more design: is there interest, can we see the source and the newest version, which speed problem is the worst?
2. Name: answered on 2027-01-01. Our program is GeoSketch, after Autodesk AutoSketch, a light 2D CAD program. Until step 3 the name was GeoDesigner, but another developer makes a UI designer for GEOS with this name. The name GeoCAD stays with Wilfried.
3. Target PC: which is the slowest one that must be usable? Proposal: the 386DX-25 with the SPEA Mercury is the lower limit for tests, a 486 or Pentium with S3 or Mach64 is the target.
4. Size of a typical drawing: how many objects?

### 0.8 Secondary goal: one core with plug-ins

Evidence: the programs Grundriss, Kuechenplaner, Gartenplan and Rettungsplan of Johannes Moeller (github.com/JMGeithain, state 2026-12-30). We compared the code lines of 12 characters or more, without comments and icons:

- Grundriss: 90 % of the lines are also in another of the four programs. Kuechenplaner 64 %, Rettungsplan 46 %, Gartenplan 39 %.
- gdraw.goh, the GeoDraw user interface, has 538 lines or less, and 97 % or more of them are the same in all four programs.
- Ten files have the same name in all four programs, and some of them are different now. A correction must be made up to four times.

Thus the special part is small: a catalog of items, some tools, and some calculations.

A model from the 1990s: AutoSketch by Autodesk, found by Thomas Hass. The sample drawing "Furnished House" of version 2.1 for Windows (screenshot on winworldpc.com/product/autosketch/2x-win) has in one file what the four planners do separately: walls and doors, furniture, a kitchen, plants and a lawn, dimensions and a title block. The parts are on the layers Floor Plan, Dimensions, Furniture and Legend. It is one general program for all of this. A review of 1994 (PC Plus 92) names occasional users as the target.

Proposal: a drawing like this is the test for our core. If GeoSketch can draw it without special code for houses, then the planners need only catalogs and small modules.

Two kinds of plug-in:

- Catalog: only data, no code. A file with groups and items: permanent number, name, real size, shape. Most furniture and plants need only this. A user can make a catalog without the SDK.
- Module: a library with code, for special functions. Examples: wall with door, shadow of the sun, check of a kitchen, list with prices.

GEOS already has models for modules: the File Manager tools (Library/FMTools, entry 0 returns a table of commands) and the Preferences modules (PrefModuleEntryType: give the UI, give information). We use the same method: a folder, token characters, a protocol number and a few fixed entry points.

Rules:

1. A document opens, prints and can be edited without its plug-in. Thus a module never stores its own object classes. Items are normal GrObj objects, see 3.1.
2. An item has a permanent number, made of the catalog and the item. It is not the position in a table. In Gartenplan it is the position, and its source warns that an insertion changes old drawings.
3. Names are in the catalog in each language, not in the document logic.
4. The core does not know furniture or plants. A module does not draw into the window directly, but asks the core for snap, layer, scale and undo.

What we do now: only keep rules 1 and 4 in the core. We do not write the interface yet. An interface with only one user is a guess. It comes after speed, units and symbols, together with two different examples: home inventory (catalog only) and garden (catalog and one module).

Not solved: where an object keeps its item number. Vardata is lost with copy and paste, see 3.4. This needs a test before the first catalog.

Rules for system limits (all planners have the same weak points, so the core must be a better example). We measured the NC geodes with geodump:

- Fixed memory of the process (dgroup with stack): GeoDraw 3.6 KB, GeoCad 1.1 of Wilfried 3.0 KB, our skeleton 5.5 KB. Grundriss 20.6 KB, Kuechenplaner 25.4 KB, Rettungsplan 20.8 KB, Gartenplan 28.7 KB. This memory cannot be swapped while the program runs. The stack is 8000 bytes in the planners, 3000 in GeoDraw, 5000 in our skeleton.
- Largest code resource: GeoDraw 3.3 KB, our skeleton 1.7 KB, GeoCad 1.1 8.2 KB. Grundriss 7.8 KB, Kuechenplaner 10.9 KB, Rettungsplan 9.0 KB, Gartenplan 7.6 KB. Only Kuechenplaner is above 10 KB in the NC version.
- Code in header files: each planner has one .goc file, which includes 12 to 17 .goh files. These contain 84 (Grundriss) to 174 (Gartenplan) functions and 47 to 65 methods. Thus the criticism of the core developers is correct: these .goh files are not headers.
- Fixed limits come from static arrays, for example 240 lines for snap in Gartenplan (WALL_MAX).
- Good in the planners: code is divided into named resources, strings are in a localizable resource, drawing uses GrObj.

Limits for our core and for each module: dgroup without stack below 1 KB, code resources below 8 KB, no functions in .goh files, tables in lmem or VM blocks, no fixed number of objects. The build checks these limits.

Cooperation: the sources of Johannes are under Apache-2.0. Catalogs and calculations can be used again with the notice. It is better to ask Johannes to make the first catalog than to copy it.

### 0.9 State of GeoCad by Wilfried Konczynski, version 1.1

We ran GCAD11D.ZIP (geos-infobase.de, files of 2000-01-23) without changes in Basebox on the current GEOS EC system. This is not the newest version: a version 1.9 of 2019 was mentioned in the community.

- It starts and works: new document, line by coordinates, dialogs. We did not test save, print, import, or speed.
- It uses the same base as we do: GrObj, ruler, text, impex. It also has its own library, parser.geo (FunctionParser).
- CAD functions: free origin, axes, position and distance from the origin in mm in a status line, measure of distances, exact input for lines (angle and length, two points), rectangles, circles, ellipses and arcs. The same dialogs change an existing object. A double click on an object opens its dialog.
- Not found in the menus, dialogs and help pages that we opened: layers, dimensions, trim, DXF, cross-hair. The texts for "Raster magnetisch" and "Objekt fangen" are in the geode, but the grid dialog did not show them.
- Problems named in its help: after a vertical scroll the vertical ruler shows a wrong zero point. Dimensions are wrong for objects that were skewed or rotated. Documents of older versions cannot be read.
- The help file was not found on the current system (error HP-01). Its internal name is "geocad" with two spaces at the end. Without the spaces, in our test copy, the help works. This is a small result that we can give to Wilfried.

Result for us: the exact input is done well there, and we should not build it again without a talk with Wilfried. What is missing there is what we plan: fast view, cross-hair, object snap, layers. Both programs use GrObj, thus a common library is possible.

### 0.10 Results of the speed test (2027-01-01)

How: menu Options, Speed Test, in a new drawing. It adds lines, rectangles and ellipses (no fill, 1 point wide) and writes DOCUMENT/SPEED.TXT. Three variants: "GrObj" is the real drawing, "list" is the same picture from one GString without GrObj, "thin" is the list with 1-pixel lines.

Machine: 86Box as 386DX-25 with S3 86C928 ISA, 1024x768, 256 colors, NC version. ATTENTION: this is not a real PC. 86Box gives engine commands no time, so the values with the engine are too good.

Redraw at 200 %, in ms, in the order GrObj, list, thin:

- 100 objects, test kernel: 1552, 1843, 201
- 100 objects, kernel of feature/fat-line-speed: 457, 398, 169
- 500 objects, test kernel: 6723, 7055, 672
- 500 objects, kernel of feature/fat-line-speed: 1834, 1527, 544

Scroll by one line with the engine, in ms, in the same order:

- 100 objects, test kernel: 190, 161, 153
- 500 objects, test kernel: 569, 502, 251
- 500 objects, kernel of feature/fat-line-speed: 401, 278, 214

Engine on and off (test kernel, GrObj):

- Empty drawing, scroll by one line: 147 ms with the engine, 2100 ms without
- 500 objects, redraw at 200 %: 6723 ms with the engine, 7395 ms without

Snap search: 20 ms with 100 objects, 85 ms with 500 objects, for each mouse event.

Cross-hair, one move: 20 ms, the same with and without the engine in 256 colors. The horizontal line needs 8 ms, the vertical line 15 ms.

Second run, by Thomas Hass: S3 driver, 800x600, 64K colors, complete up to 2000 objects. PC: Pentium Pro 180 MHz, SPEA Mirage P64 (S3 Vision864, 2 MB, AT&T 21C498 DAC), kernel without feature/fat-line-speed. Values in ms, first with the engine, then without:

- Empty drawing, scroll by one line: 26, 451
- 500 objects, redraw at 200 %, GrObj: 211, 297
- 500 objects, redraw at 200 %, list: 219, 278
- 500 objects, redraw at 200 %, thin: 43, 105
- 2000 objects, redraw at 200 %, GrObj: 793, 851
- 2000 objects, redraw at 200 %, list: 859, 880
- 2000 objects, redraw at 200 %, thin: 136, 221
- 2000 objects, scroll by one line, GrObj: 159, 585
- Cross-hair, one move: 1.5, 4.8
- Snap search, 500 objects: 9. 2000 objects: 37. The engine has no influence.

What this shows:

1. GrObj is not the problem. With the test kernel it is as fast as the list. With the faster kernel it needs 15 to 20 % more for a redraw.
2. The time goes into wide lines. Thin lines are about 8 to 10 times faster with the test kernel and about 3 times faster with the faster kernel. In the second run they are 5 to 6 times faster from 500 objects.
3. The engine makes scrolling fast, but helps little with the redraw of wide lines. With thin lines it helps: 2.5 times faster with 500 objects in the second run.
4. The snap search is too slow from some hundred objects. It needs an index by area (done, see 0.12).
5. Cross-hair method A is usable: up to about 50 moves per second. Method B is not necessary now. In 64K colors the engine draws the inverted lines, and a move is 3 times faster.

Decision (Thomas Hass, 2027-01-01): keep GrObj, no CAD object format of our own. Next: a display mode with thin lines, the index by area, pan with a held button and zoom at the pointer.

Not measured: text, curves, filled objects.

### 0.11 Thin lines on the screen

View, Thin Lines on Screen: all lines have a width of 1 pixel on the screen. Colors, fill and text do not change. Print, export and copy use the real widths.

GrObj has no switch for this. The quick view of GrObj (draft mode of GeoDraw) also draws thin lines, but all in black and without fill, thus the colors of the layers are lost.

How it works: all objects of a document read the line width from one element array. CadBodyClass sets the widths in this array to 0, calls the superclass to draw, and sets the real widths again (View/thinline). The block stays locked and is not marked dirty, thus the file does not get the changed widths.

Alternative: a new flag in GrObjDrawFlags of the GrObj library. This is cleaner and other programs can use it, but each user then needs a new library. It is a good candidate for a separate branch.

Redraw at 200 % on the emulated 386DX-25 of 0.10, engine on, in ms, first with the real widths, then with thin lines:

- 100 objects, test kernel: 1585, 270
- 100 objects, kernel of feature/fat-line-speed: 451, 231
- 500 objects, test kernel: 6648, 996
- 500 objects, kernel of feature/fat-line-speed: 1859, 855

Scroll by one line with 500 objects: test kernel 577, 354. Kernel of feature/fat-line-speed 385, 320.

With thin lines GrObj needs about 1.4 to 1.5 times the time of the same picture without GrObj. Now the work of GrObj for each object is visible, and no longer the wide lines.

Real PC, by Thomas Hass: the Pentium Pro 180 of 0.10, engine on. Values in ms: real widths with the stock kernel, real widths with the kernel of feature/fat-line-speed, thin lines with the stock kernel, thin lines with the kernel of feature/fat-line-speed:

- Redraw at 200 %, 100 objects: 59, 26, 24, 24
- Redraw at 200 %, 500 objects: 214, 81, 60, 58
- Redraw at 200 %, 2000 objects: 797, 259, 216, 211
- Scroll by one page, 500 objects: 330, 105, 91, 87
- Scroll by one page, 2000 objects: 1170, 407, 343, 330
- Scroll by one line, 500 objects: 47, 42, 41, 40
- Scroll by one line, 2000 objects: 166, 125, 120, 118 (empty drawing: 26)
- Zoom 100/200 %, 2000 objects: 706, 432, 423, 407
- Snap search, 2000 objects: 37, 36 (thin lines do not change it)

The kernel makes the normal redraw 2.2 to 3.1 times faster. Thin lines make it 2.5 to 3.7 times faster with the stock kernel, but only 1.1 to 1.4 times with the new kernel. Thus both reach nearly the same speed on this PC. The stock kernel needs the thin lines, the new kernel hardly needs them. On the 386 thin lines still halve the time with the new kernel.

With thin lines GrObj needs 1.2 to 1.7 times the time of the same picture without GrObj.

One value of the last run does not fit: scroll by one page, 2000 objects, thin list: 367 ms, 244 ms in the two runs before. It is slower than the same list with real widths (305 ms), so it is probably a disturbance.

### 0.12 Index by area for object snap

Snap/snapidx has all end points of the visible lines of one drawing in tiles of 32 x 32 points. A search looks only at the tiles near the pointer.

- The index is only in memory (swapable blocks of 7 KB, 512 points each) and never in the file. It needs 14 bytes for each point, thus 28 bytes for each line.
- There is one index for the program. Snap in another drawing makes a new one.
- Each change of an object removes the index. The next snap makes it again. The library tells us each change with MSG_GROBJ_ACTION_NOTIFICATION, and CadBodyClass also intercepts MSG_GB_ADD_GROBJ and MSG_GB_REMOVE_GROBJ.
- The library does not relocate the optr of the action notification in a file. Thus CadBodyClass sets it each time a drawing opens, without a change of the file.
- If there is not enough memory, or more than 51200 points, snap looks at all objects as before.
- The EC version compares each result with a search in all objects, and stops with a fatal error if they differ.

Snap search for one mouse event, before and now, in ms:

- 386DX-25 of 0.10, 500 objects: 85, 1.2
- Basebox, 2000 objects: 63, 0.1

Making the index after a change, in ms:

- 386DX-25: 25 with 100 objects, 104 with 500 objects
- Basebox: 20 with 500 objects, 89 with 2000 objects

This is the time of 1 or 2 old mouse events, and it comes once after each change. The new values are for a place without end points near it.

Would an index help to scroll? The speed test now measures how long the library needs to look at all objects when nothing is to draw. There are two parts: the objects ("walk objects"), and after that the handles of the selection. The library sends the message for the handles to each object, also when nothing is selected ("walk handles" is both together). In ms:

- 386DX-25, 500 objects: objects 23, both 86. Scroll by one line with real widths and the kernel of feature/fat-line-speed: 387.
- Basebox, 2000 objects: objects 100, both 159. Scroll by one line with real widths and the test kernel: 404.

Conclusions:

1. On the 386 an index for drawing can save at most 86 of 387 ms. The rest is drawing and the scroll itself.
2. About 63 of these 86 ms are the handles. CadBodyClass can skip them without an index when nothing is selected.
3. Thus: first skip the handles. Decide about an index for drawing with values of a real PC.

### 0.13 AutoSketch 2.1: what its help says

Source: the help file, the readme and the folders of a copy of AutoSketch 2.1 for Windows (1994/95) that Thomas Hass has installed. We use only ideas. Its drawings, parts, fonts and patterns belong to Autodesk and do not go into our tree.

Same as GeoSketch now: zero is at the lower left corner and Y goes up, the rulers show the current unit, and the status bar has the coordinates.

Model of the scale: AutoSketch stores objects in real size, and a "sheet" has a scale for the print. One drawing can have more than one sheet with different scales. GeoSketch stores the size on paper, because GrObj uses points with 16 bits for the size of an object. Thus there is one scale for each drawing, and a new scale changes the real size of the existing objects.

Numeric input: GeoSketch uses most of the forms of AutoSketch, see 3.6. It does not use the long forms r(8,4), p(7,30) and a(7,30), because @ and < do the same.

Ideas for later steps:

- Coordinate display: absolute, relative or polar. A double-click on it opens the units dialog.
- The user moves the origin with the rulers.
- Attach (our object snap): end point, midpoint, center, intersection, perpendicular, tangent, quadrant, nearest point. Each has a switch, and one switch is for all.
- Parts (our symbols): each drawing can be a part. It has a part base, the point at the pointer when the part is inserted. Insert can scale and rotate. Inserted objects are normal objects without a link, as in 7.3. The samples are a door, windows, a sink, a refrigerator, a table and a tree: a good size for our first catalog.
- Dimensions are associative: they change with the object.
- Keys: F5 move, F6 copy, F7 stretch, F8 pan, F9 last zoom, F10 zoom box. Alt+F5 to Alt+F8 switch ortho, grid, snap and attach.
- Inches with fractions (1-3/4") and feet with inches (3'-2 1/2").
- DXF: a group becomes a block, a box becomes a closed polyline. Blocks with different X and Y scale are ignored. An unknown line type becomes solid.

Speed: its readme tells the user to hide text and fills, to switch off layers, to close the Aerial View, and to switch off the undo file. Thus the redraw was the limit for this program too.


## 1. Scope

GeoSketch is a 2D technical drawing application. It has the tools and controllers of GeoDraw and adds exact input, object snap, layers, dimensions, edit commands and DXF.

The user works on paper of a real size. The drawing has a scale, for example 1:10. All input and all displayed values are real sizes. Printing is 1:1 from the paper, thus the print is always to scale.

Not in phase 1: constraints, parametric symbols, associative dimensions, isometric helpers, plotter output, HPGL, and SVG work of our own. An SVG translator exists in Library/Trans/Graphics/Vector/Svg.


## 2. What exists and what we reuse

GeoDraw (Appl/GeoDraw) is written in Esp and UIC, not in GOC. We cannot copy its code into a GOC application. We use it as the model for the UI tree, the document format and the controller setup.

GOC models for the same work:

- Appl/SDK_C/GrObj/DupGrObj: smallest GOC application with document control, GrObjBody, GrObjHead and GrObjToolControl.
- Appl/SDK_C/Rulers: rulers in GOC.
- Appl/GeoFile: large GOC application with GrObj, rulers and multiple sources.
- Appl/CWrite: partial GOC version of GeoWrite, with a GrObjBody subclass.
- Library/Trans/Graphics/Vector/Svg: vector translator with a GOC adapter, the model for DXF.
- github.com/JMGeithain: freegeos-geogrundriss, -kuechenplaner, -gartenplan and -rettungsplan are GOC programs with the full GeoDraw UI, wall, door and dimension tools, and a drawing scale (Apache-2.0). Good reference for the UI in GOC and for scale arithmetic.

We do not take these solutions from the JMGeithain programs: code in .goh files, a second set of drawing tools beside the system tool controller, mouse handling in the body, and the miter limit as a hidden object mark.

System parts that we use without change:

- Tools: GrObjToolControl, GrObjBitmapToolControl, GenToolControl (Customize Toolbars).
- Attributes: GrObjLineAttrControl, GrObjAreaAttrControl, the GrObj color selectors, GrObjDefaultAttributesControl. Arrowheads on lines are part of GrObjLineAttrControl. There is no separate arrowhead controller: GrObjArrowheadControlClass is disabled in the library.
- Geometry: GrObjRotateControl, FlipControl, ScaleControl, SkewControl, NudgeControl, AlignDistributeControl, AlignToGridControl, DepthControl, GroupControl, ArcControl, CustomDuplicateControl, LocksControl.
- Ruler: RulerTypeControl, RulerGridControl, RulerGuideControl, GuideCreateControl, RulerShowControl.
- Text: the standard text controllers.
- Document: GenDocumentControl, GenDocumentGroup, GenDisplayControl, GenViewControl, PageSizeControl, PrintControl, GenEditControl (undo, clipboard).
- Exchange: ImportControl, ExportControl.

Primitives that the library already has: line, rectangle, rounded rectangle, ellipse, arc, polyline, polycurve, spline, text, regular polygon (MSG_GB_CREATE_POLYGON) and star. A circle is an ellipse with equal sides.


## 3. Main design decisions

### 3.1 Drawing objects are normal GrObj objects

GeoSketch stores only library classes: LineClass, RectClass, EllipseClass, ArcClass, SplineGuardianClass, text guardians and GroupClass. A dimension is a group of lines and text. A symbol is a group.

Why: all system controllers, undo, clipboard, print and GeoDraw can then work with each object. There is no GeoSketch geometry class in a document that another program cannot load.

### 3.2 Tools go into the system tool controller

GrObjToolControl accepts tools from the application. The vardata ATTR_GEN_CONTROL_APP_TOOLBOX_UI names a GrObjToolItem object. GrObjToolControl adds it to its own item group (MSG_GEN_CONTROL_ADD_APP_TOOLBOX_UI in Library/GrObj/UI/uiToolControl.asm). The item contains a tool class and one word of data. GrObjHead then creates a floater of this class.

GeoWrite uses this for its Edit Text tool, and GeoDraw uses the same mechanism for the pointer in the bitmap tools. Thus no private tool set is necessary.

Each CAD tool is a subclass of PointerClass, in the same way as ZoomPointerClass in the library. A pointer floater never goes into the document. The tool handles the MSG_GO_LARGE_... mouse messages and creates library objects through the body.

The pointer, the text tool and all other GeoDraw tools keep their icons and their meaning.

Limit: Customize Toolbars moves and hides the whole Object Tools group, with our tools in it. Single tools can be switched only for the tools that the library knows as features. Our tools have no feature bit. To change that, the library must change. This goes to KNOWN_ISSUES.

Actions that are not tools (layers, snap settings) become GenControl subclasses, each with its own GenToolGroup. They can be placed with Customize Toolbars, and each feature can be switched.

### 3.3 Snap goes through the ruler

GrObj sends the mouse points to the VisRuler object of the body (MSG_VIS_RULER_RULE_LARGE_PTR) when it creates or resizes an object, and for polyline points. With grid snap on, the ruler then calls MSG_VIS_RULER_SNAP_TO_GRID_X and _Y on itself, with the full point.

CadRulerClass is a subclass of VisRulerClass. It handles these two messages: if an object snap point is near, it returns this point, else it calls the superclass. Thus snap works for all library tools and for our tools, without mouse code in the body. These messages have a correct prototype in ruler.goh, so this is possible in GOC.

Details:

- The body asks the ruler for its constrain strategy to find out if snap is on. CadRulerClass also reports snap as on when only object snap is active, and then does not round to the grid.
- Guide lines win over object snap, because the library tests them first.
- When an object is moved with the pointer, the library uses the relative grid. Object snap is not active there. For exact moves there is a Move tool with base point and target point.
- Ortho mode: the library already has a constrain mode for horizontal, vertical and diagonal (the GOFA_CONSTRAIN flag). Ortho switches on horizontal and vertical only, thus our tools do it, and the ruler does it for library tools if the test in section 10 is good.

Snap types: grid, endpoint, midpoint, center, intersection, perpendicular. Order when more than one is near: endpoint, intersection, midpoint, center, perpendicular, grid.

### 3.4 A layer is a GrObj style

Each GrObj attribute element contains a style token (SSEH_style in Library/Styles). The token stays when the user changes a color or width of the object. Styles have names, are stored in the document, and are copied with the clipboard.

A layer is one GrObj style: name, line color, line width, line type and area attributes. "By layer" is then the normal behavior: when the style changes, all objects with this style follow. An object with its own color stays on its layer and keeps its own color. "Return to base style" means "by layer" again.

Visibility, lock and print flags are not part of a style. They are in the layer table in the map block, one record for each style token. To hide a layer, GeoSketch sets GOL_DRAW and GOL_SELECT in the locks of its objects. To lock it, it sets GOL_SELECT. We do not use GOL_SHOW, because Show All of GrObjHideShowControl clears that bit.

Consequences:

- GeoSketch does not show the GrObj style sheet controller. The layer controller replaces it.
- Applying a layer to selected objects also makes it the current layer. This is library behavior.
- Text color is a text attribute, not a line attribute. It does not follow the layer.

Alternatives that we rejected:

- One GrObjBody for each layer: selection, grouping, depth and the controllers work only in one body.
- The reserved word of the attribute element: the EC library stops if it is not zero (GrObjCheckGrObjBaseLineAttrElement).
- Vardata on the object: the transfer format does not copy it, thus copy and paste would lose the layer.
- A subclass for each shape: see 3.1.

### 3.5 Commands that cut objects

Trim, Extend, Break, Fillet, Chamfer, Offset, Stretch and Explode make new library objects with the attributes of the old one (the tokens of line and area attributes, thus also the layer) and delete the old one. The undo of the library is then sufficient.

Make Area (Tools/area) connects the selected lines and arcs to closed outlines and makes one closed spline from them. The library fills a spline with the odd-even rule, thus an inner outline is a hole. Hatches, colors and patterns then are normal area attributes, and there is no own hatch code.

Geom/cadcurve knows only two kinds of curves: a line and a part of a circle. CadObjGetCurves gives the curves of an object: one, or four for a rectangle. A position on a curve is one number. All commands are then calculations with positions, and the same code works for lines and circles.

An arc from these commands has the close type ACT_OPEN and no area. The library calls ACT_OPEN illegal for a filled arc, but draws the outline correctly.

### 3.6 Coordinates

The document uses points (1/72 inch) on paper with a 16 bit fraction, as in GeoDraw. One step is about 5 nanometers on paper, or about 5 micrometers at 1:1000. This is sufficient.

CadUnits converts between paper points and real units. Input and output use the real unit (mm, cm, m, inch), the scale and the user origin, with Y upward. Only CadUnits knows these rules.

Zero is the lower left corner of the page. The document itself counts Y downward from the top, as all GrObj documents.

CadUnits calculates with integers of 96 bits. Thus the results are exact, also at 1:10000, and no coprocessor is necessary. The host test compares it with 128 bit integers.

Calculation is in fixed point. Intersection and fillet need more range, thus they use DWFixed, or the math library where fixed point is not sufficient. The choice is made with the host test in section 9.

The ruler library has no drawing scale: VRI_scale is the zoom factor of the view. But it draws nothing for the type VRT_CUSTOM and leaves this to a subclass, as the Spreadsheet library does. CadUnitsRulerClass uses this and shows real sizes with Y upward. Library/Ruler does not change. CadUnitsRulerClass is the class of the vertical ruler and the superclass of CadRulerClass.

The grid starts at the zero point. Its dialog and the Guidelines dialog belong to the library and show sizes on paper. A horizontal guideline counts from the top of the page.

Numeric input is the field Point in the status line. It is enabled while a CAD tool is active. Forms:

- 5;27 is a position, @8;4 is a distance from the last point
- 7<30 and @7<30 are a length and an angle in degrees, counterclockwise from the X axis
- @ alone is the last point, for example to continue at the end of a line
- a number can have a unit: mm, cm, m, in, ft, " or '. 5'6" also works.

The semicolon separates X and Y in all languages. A comma also works if it is not the decimal separator.

A typed point does not snap. The tool gets it with MSG_CAD_TOOL_USE_POINT, the same message as for a click after the snap. Thus each new tool based on CadToolClass has numeric input without more code. A point outside of the page is refused, because the user could not reach the object.

The user does not click the field first: CadViewClass gives it the focus when the first character of a point is typed. This is in the UI thread, before GrObj sees the key. GrObj uses 0, - and = as shortcuts. Enter clears the field at once, and the text goes to the document in a block. Thus fast typing loses nothing.

CadPointRead has its own sine with 32 bits. GrQuickSine has 16 bits, and at 1:100 its error would be visible in millimeters.


## 4. Document format

VM file through GenDocumentControl, token GSKD, own protocol number, version 2.0. Version 1.0 was only used before the units existed, and it is refused.

Map block, all fields documented in Main/document.goh:

- header: format version and size of the map block, so that later versions can add fields at the end
- VM block with body, attribute manager and rulers, as in GeoDraw
- page width, height, orientation and margins, as in GeoDraw
- unit, scale numerator and denominator, decimal places, user origin (CadUnits, done in version 2.0)
- snap flags, snap distance, ortho flag
- dimension settings: text size, arrow length, extension line offset
- VM block of the layer table

Layer table: chunk array. Each record has the style token, the flags (hidden, locked, no print) and reserved bytes. The name and the attributes are only in the style.

Rule: a minor version adds fields at the end, a major version has a conversion handler. ATTENTION: without a handler for MSG_GEN_DOCUMENT_UPDATE_EARLIER_INCOMPATIBLE_DOCUMENT the library opens the old file, although its documentation says the opposite. Unknown newer major versions are refused by the document control.


## 5. Class tree

- CadProcessClass from GenProcessClass: application start, commands that have no better owner.
- CadDocumentClass from GenDocumentClass: create, attach, detach, save, page size, print, import, export.
- CadBodyClass from GrObjBodyClass: layer changes, snap candidates, undo chains for CAD commands. Stored in the document, exported.
- CadUnitsRulerClass from VisRulerClass: ruler with real sizes. Stored in the document, exported.
- CadRulerClass from CadUnitsRulerClass: object snap. Stored in the document, exported.
- CadPointFieldClass from GenTextClass: numeric input. CadViewClass from GenViewClass: the first key of a number goes to this field. UI thread.
- CadToolClass from PointerClass: all CAD commands. It has the picked points, rubber band and status text. The data word of the tool item is the command (CadCommand). A table in UI/strings.goc has the number of points, flags, name and prompts of each command. One class saves dgroup. A command is a case in MSG_CAD_TOOL_USE_POINT and a routine in Tools/draw, Tools/modify or Tools/edit.
- CadLayerControlClass from GenControlClass. Snap, input and scale do not need a controller: they are in normal menus and dialogs, and there is only one active document.

There is no CadHeadClass. GrObjHeadClass is used directly.


## 6. Files and resources

Folder Appl/GeoSketch, geode name gsketch, files gsketch.geo and gsketchec.geo. Layout as in TechDocs/Markdown/WhitePapers/pmultiplesource.md (on GitHub in bluewaysw/pcgeos since 2026-12-25). Subfolder names start with a capital letter. No code file is in the top folder.

- gsketch.gp, gsketch.rev, local.mk
- gsketch.goh: start here. Includes all other headers in reading order, with one comment line for each.
- globals.goh: extern declaration of the one global structure, global.xxx, each field documented. The definition is in Main/process.goc.
- DESIGN.md, CHANGELOG.md, KNOWN_ISSUES.md
- Art: application icon, document icon, tool icons
- UI: appui (application, primary, menus, toolbars), dialogs, doctempl (display, body, ruler templates), strings
- Main: process, document, body
- Units: cadunits (conversion, number text), unitrulr (ruler), unitsui (status line, dialog)
- Geom: cadgeom (numbers, intersection, distance, angle), cadcurve (line, circle and arc), objgeom (geometry of GrObj objects, also in groups)
- Snap: cadruler (the class), snapidx (index by area)
- Layer: cadlayer (table and styles), layerctl (controller)
- View: cadview, crosshr (cross-hair), thinline
- Tools: cadtool (the class), draw, edit, modify, measure, dimens
- Input: cadpoint (reads the text of a point), pointui (field in the status line)
- Dxf: dxfread (numbers, matrix, text), dxfin and dxfmake (import), dxfout (export), dxfcolor
- Fast: fastManager.asm, 64-bit multiplication and division
- Speed: speed test of section 0
- Tests: host tests for Units, Geom and Dxf, and a check of the geodes. With a NO_MKMF file

Each pair is one .goh with the class or prototypes and one .goc with the code. Each .goc is one code resource. Target 6 to 8 KB, limit 10 KB. Methods of one class in more than one file use @extern method.

Function names have a module prefix: CadUnits..., CadGeom..., CadSnap..., CadLayer..., CadTool..., CadDim....

Threads: head, body, ruler and document objects are in "object" resources (application thread). Controllers and menus are in "ui-object" resources (UI thread).

Tables are in lmem resources and are locked with MemLock. No large static arrays in dgroup.

DXF is a part of GeoSketch, not a library of Impex. See 7.4.

Language: the source text is English. The German version is made with ResEdit. All text is in chunks without a fixed length, and messages use UserStandardDialogOptr.

Each file header has: purpose, author, and one of three levels of AI use: AI-generated, AI-supported or AI-assisted. The About box shows the author and the level for the program.


## 7. Functions

### 7.1 UI tree

- File: document control, Import DXF, Export DXF, Page Setup, Print
- Edit: edit control (undo, cut, copy, paste, delete, select all), Select by Window, Paste at Point
- View: view control, zoom commands, cross-hair, length and angle, thin lines, grid, guidelines, handles
- Insert: line, connected lines, rectangle, circles, ellipse, arcs, polygon (radius to a corner or to a side), text at a point, parts
- Modify: move, copy, rotate, mirror, scale, match attributes, trim, extend, break, fillet, chamfer, offset, stretch, explode, make area, arrays
- Measure: distance, angle, area, point, properties, and the dimensions with their settings
- Layer: layer dialog (small, can stay open; names in dialogs of their own)
- Format: line, area, color, arrowheads, text controllers
- Options: ortho, object snap, units and scale, origin, Customize Tool Bars, Save Options
- Window, Help

Toolbars: function bar on top, Object Tools on the left, layer and snap bar, status line below the drawing.

### 7.2 Edit commands

Each command is one undo chain (MSG_GEN_PROCESS_UNDO_START_CHAIN and END_CHAIN). Rotate, mirror, scale and array use existing GrObj messages. Trim, extend, offset and fillet work with line, circle, arc and straight polyline. Other objects are refused with a message.

Hatching uses the system hatch patterns of the area attributes (vertical, horizontal, 45 degree, 135 degree, brick, slanted brick). Line types are the system line styles: solid, dashed, dotted, dash-dot, dash-dot-dot. Dash-dot is the centre line.

### 7.3 Parts (symbols)

A library of parts is a scrapbook file. The system program Scrapbook makes and changes it: copy objects, paste them there, type a name. Objects in a scrapbook keep the GrObj format, thus nothing is lost. GeoSketch inserts a part with Part in the Insert menu. It reads the file for a moment, puts the part into the quick-transfer item, and sends MSG_GB_QUICK_PASTE, thus the clipboard does not change. An inserted part is a group of normal objects, without a link to the library.

Scale: the document notes of the scrapbook contain it, for example "Furniture, 1:50". The notes are a standard attribute of each GEOS file, and Scrapbook has a dialog for them. Thus a user can give a library a scale without a new file format. Without a scale the parts keep their size on paper.

Layer: a part goes to the current layer, as all new objects. Lines with their own color or style keep them.

Libraries: the folder Parts has six of them with 74 parts, and the script that draws them. They are catalogs in the meaning of 0.8: only data, and a new one needs no code. The item number of 0.8 is still open.

Changed on 2027-01-02. The first plan was a GeoSketch document with named groups. It needed a new palette and a new way to name groups, and the scrapbook already has both.

### 7.4 DXF

GeoSketch reads and writes DXF itself, not with an Impex translation library. Changed on 2027-01-02, because the exchange format of Impex for graphics is a GString:

- Import: the library makes one GString object from the file, which cannot be edited.
- Export: a GString has no layers and no real sizes, and the translator would have to find circles and arcs again.

The import reads the file three times: layers, blocks and the largest number, then the bounds, then the objects. Thus the file is never in memory, and the scale is known before the first object.

Objects are written with their real size, in the unit of the drawing. For other programs, the normal exchange with GString and the SVG translator still works.


## 8. Steps

Each step ends with EC and NC builds without warnings, aihelp.py lint, a run in Basebox with the EC target, and an entry in CHANGELOG.

- Step 0: skeleton (section 11)
- Done before the numbered steps: cross-hair, thin lines, snap index (section 0), first layer functions
- Step 1: units, scale, real size in rulers and status line, numeric input for a line (done)
- Step 2: move, copy, rotate, mirror, scale, arrays, switches for object snap and ortho (done)
- Step 3: parts from scrapbooks (7.3, done) and a first small catalog, hatch and line presets (area patterns of the system are done)
- Step 4: dimensions, measure, zoom commands (done)
- Step 5: trim, extend, break, offset, fillet, chamfer, stretch, explode (done)
- Step 6: DXF export and import (done)
- Step 7: rest of the layers (rename, delete, lock), page setup and print (done), German version, help

Thomas Hass changed the order on 2027-01-01, after the comparison with AutoSketch: a house plan with furniture needs symbols before dimensions and DXF. Symbols are also the first use of the common core of 0.8.


## 9. Tests

Host test (plain C, no framework): CadGeom and CadUnits with known results, limits and overflow.

GUI test in Basebox with geostest.py, for the problems that were reported for Notensatz:

- Selection: click object A, then object B. Only B has handles.
- Deselect: click on empty paper.
- Frame selection of two objects.
- Focus: the Delete key works after a click in the drawing, and after a toolbar was used.
- Drag: no remains of the rubber band after the drag, also after Esc.
- Flicker: one object is changed, and only its area is redrawn.
- Rotate left is counterclockwise, rotate right is clockwise.
- Depth: bring to front and push to back with two objects that overlap.
- Shift and Ctrl with the library tools behave as in GeoDraw.
- Customize Toolbars: move Object Tools to another bar. All tools, library and CAD, still work.
- Save, close, open: same objects, layers, locks and scale.
- Undo and redo for each command.


## 10. Proven and not proven

Tested in Basebox with the EC version on 2027-01-01, see CHANGELOG.md:

1. Yes: a PointerClass subclass from the application works as a tool in GrObjToolControl.
2. Yes: CadRulerClass receives SNAP_TO_GRID_X and _Y for line, rectangle, polyline and resize.
3. Yes: the style token stays on an object after a color change, save, load, copy and paste. Paste also brings the layer into the other document.
4. Yes: an application subclass of VisRulerClass in the document loads again after a restart.
5. Partly: hide and show use MSG_GEN_PROCESS_UNDO_IGNORE_ACTIONS(FALSE), which keeps earlier undo actions by its definition. That the earlier actions stay was not tested.
6. Found: MSG_GB_ADD_GROBJ makes the undo action, but in a chain without a name, and Undo is then disabled. The caller must put it into a chain with a name.

Still open:

7. Time of the snap search with 500 objects on a slow machine. If it is too slow, the snap points are collected once at the start of a drag.

Known errors in the C headers: several GrObj messages have no usable C prototype. Example: MSG_GB_CREATE_GROBJ_TRANSFER_FORMAT. MSG_VIS_RULER_RULE_LARGE_PTR has the same problem. MSG_GOAM_GET_STYLE_ARRAY and the two attribute array messages declare the wrong return register, and MSG_META_STYLED_OBJECT_APPLY_STYLE has no parameters: Main/body.goh has prototypes for them. GROBJ_VM_ELEMENT_ARRAY_CHUNK has a typing error and does not compile. This design does not need the first two from C. If a later step does, the correction goes upstream to the header or into one small Esp file, with the reason in a comment.


## 11. Step 0: the skeleton

Files: gsketch.gp, gsketch.rev, local.mk, gsketch.goh, globals.goh, Art (one icon), UI/appui, UI/doctempl, UI/strings, Main/process, Main/document, Main/body, Snap/cadruler, Layer/cadlayer, Layer/layerctl, Tools/cadtool, Tools/linetool.

It can do this:

- create, open, save and close a document with one page, rulers and a grid
- draw with all GeoDraw object tools
- draw a line with the CAD line tool, which is an item in Object Tools
- snap to grid for all tools, and snap to endpoints as the test of 3.3
- show a layer controller: list, new layer, set current layer, move selection to layer, hide and show
- EC and NC build without warnings

State: done, see CHANGELOG.md.


## 12. Build test

Date: 2027-01-01. The unmodified sample DupGrObj was built outside the source tree with mkmf, pmake depend and pmake full. EC and NC: 0 warnings, 0 errors. It was not started in the emulator. Thus the tools on this machine can build a GOC application with GrObj.


## 13. Questions

The design was approved on 2027-01-01 with the proposals below. Question 1 is still open: nobody has asked Wilfried yet.

1. Name. A program GeoCAD by Wilfried Konczynski already exists (first prize in a 1997 contest, version 1.9 in 2019). Two geodes with the name geocad on one system are a conflict. Do we ask Wilfried for permission or for cooperation, or do we use another name? Decision of 2027-01-01: the name is GeoSketch, thus there is no conflict. The geode is gsketch, because a permanent name has 8 characters or less.
2. Layers as GrObj styles (3.4): agreed? It gives "by layer" without extra code, but there are no other GrObj styles for the user.
3. Location of the source. Proposal: branch feature/geosketch from upstream/master in a new worktree ~/pcgeos-geosketch, folder Appl/GeoSketch. ~/GeoCAD then keeps only notes.
4. Ruler with drawing scale and Y upward. Answered: possible in our subclass without a change of Library/Ruler, see 3.6. Done.
5. Manufacturer ID for the tokens GSKN and GSKD. Proposal: 16431 (Breadbox), as for other programs in the tree.
