# GeoSketch - Changes

## 2027-01-02, step 16: menus and Layers dialog after the first review

Written by AI (Claude), not yet reviewed by a person. Reviewed in use by Thomas Hass: the names of the menus and the size of the dialog.

- The menu Draw has the new name Insert, because Text and Part do not draw. Its entries Insert Text and Insert Part are now Text and Part.
- Cross-Hair, Length and Angle, Thin Lines on Screen, Grid, Guidelines and Handles are now in the View menu. Options has the settings for the input and for the program: Ortho, Object Snap, Units and Scale, Set Origin, tool bars. The saved options stay valid.
- The Layers dialog is small, so that it can stay open during the work: a list and one row of icons. It opens at the right side. Before, it had eight text buttons and a field for the name.
- New Layer and Rename Layer ask for the name in a dialog of their own. Rename Layer starts with the old name.
- The selected row of the Layers dialog stays after a command, if the current layer is the same. Before, it always went back to the current layer.

Design: the icons are from other GEOS programs, see Art/layericn.goh. Only the eye and the icon for Move Selection Here are new. No new class and no new message, dgroup stays at 1008 of 1024.

Tested in Basebox. EC with Motif: Cross-Hair, Thin Lines, Grid, Guidelines, Text and Part at their new place, a shortcut key, save and load of the options, the icons New, Rename, Hide, Lock, Move and Delete, a name that exists, Cancel, draw with the open dialog. EC with ISUI: layout and bubble help. NC with Motif: the three menus, a plan with parts, a drawing with dimensions, the icons New, Rename, Hide, Make Current and Delete. DXF test files: the same result as before.

Not tested: 386 and real PC, 640x480, black and white display, the submenu Handles at its new place, the result of Use Current Line with the new icon.

## 2027-01-02, step 15: part libraries

Written by AI (Claude), not yet reviewed by a person.

- Six part libraries with 74 parts in the folder Parts: Doors and Windows, Furniture, Kitchen and Bath, Garden, Electrical Symbols, Drawing Symbols. They are scrapbook files. Parts/README.md tells how to install them and how to make more.
- Insert Part starts in the folder Parts of the Document folder, if it exists.
- Insert Part reads the scale of the parts from the document notes of the scrapbook, for example "Furniture, 1:50", and sets Keep Real Size and the scale.
- Insert Part has an angle.
- Insert Part keeps the selected part when the dialog opens again. The list shows longer names.
- A new part is completely on the current layer. Before, its lines stayed on the layer "Normal" of the scrapbook, which was visible after Ungroup and in a DXF file.
- Groups are hidden, shown and locked with their layer. Before, a group had no layer, thus dimensions, polygons and parts stayed visible.

Design: no message and no class, dgroup stays at 1008 of 1024. Save Options does not keep Keep Real Size any more, because the library decides.

Tested in Basebox. EC: all six libraries in the dialog, parts with 0, 30 and 90 degrees, center and lower left corner (exact to 0.001 mm in an exported DXF file), 1:100 and 1:25 in a drawing of 1:50, undo and redo, a part with a red line and a blue dashed line on another layer, hide, show, lock and unlock a layer with a part, hide with a dimension, a plan with parts from four libraries, save, close, open, and the same DXF file after that. NC: Kitchen and Bath with an angle, undo and redo. Parts/chkparts.py: 74 parts, 0 errors. DXF test files: the same result as before.

Not tested: 386 and real PC, a part with text, groups with objects on different layers.

## 2027-01-02, step 14: areas, polygons, text at a point

Written by AI (Claude), not yet reviewed by a person.

- Modify menu, Make Area: the selected lines, arcs and circles are the outline of a new object with a color or a pattern. Outlines in other outlines are holes. The lines stay, and the area is behind them. It is a spline of the library, thus Area Color and Pattern and GeoDraw can change it. If new shapes have no area, it gets the pattern with lines of 45 degrees.
- Draw menu, Polygon by Side: both ends of a side, the polygon is at the left of it.
- Polygon Settings: the radius goes to a corner or to the center of a side.
- Polygons show their outline while the pointer moves.
- Draw menu, Insert Text: one line of text at a point, on its base line. The point is at the left, center or right of the text, with any angle. The font and the size come from the Text menu. The dialog can stay open: each click uses its text.
- Measure menu, Center Mark: a cross at the center of a circle or an arc. Its size is the size of the line ends in Dimension Settings.
- Edit menu, Select by Window: two points make a window, and all objects that are in it or cross its border are selected. The pointer selects only objects that are fully in its frame. For lines, circles, arcs and rectangles this is exact, for text, groups and other objects it uses their bounds.
- Modify menu, Match Attributes: the selected objects get the line, the area and the layer of the object that the user clicks, also in groups. Text does not change.
- Icon of the program in color and in black and white.
- Options menu, Handles: the controller of the library for the size of the selection handles. "Invisible Handles" shows only the center of each object.

Speed with 800 selected lines, basebox with 4500 cycles (approximately a 386DX-25, not a real PC), NC:

- Select All: 60 s, with invisible handles 15 s. Remove the selection: 28 s, with invisible handles 19 s. This time is in the GrObj library.
- Make Area from these 800 lines in random order: 75 s. Our part (read the lines, connect them) is 10 s, the library needs 24 s to remove the selection, the rest is mostly drawing.

Corrected:

- Move, Copy, Rotate, Mirror, Scale and the arrays: the EC version stopped with KR-06 when a click selected an object exactly at one of its handles, for example at the middle of a line. The tool returned the flag for a new pointer image to the system, but a C method cannot return the image.
- Save Options did not write the settings of the dialogs Array Settings, Polygon Settings, Dimension Settings and Insert Part. The library sends the message to the children only with ATTR_GEN_INIT_FILE_PROPAGATE_TO_CHILDREN. The step that added Dimension Settings said that this works, which was wrong.
- Imported text with an alignment at the right or the center was 4 or 2 points too far to the left.

Design: no class and no message, thus dgroup stays at 1008 of 1024. An arc is a Bezier curve for each 90 degrees or less.

Tested in Basebox, EC and NC: lines with an arc and a polygon as a hole, more than one outline, undo, redo, rotate, mirror, scale, zoom, save and open, an open outline (a message). Insert Text with each alignment and with an angle, without text (a message). Center Mark on a circle, an arc, and a line (a message). Select by Window with a line, circle, arc, rectangle, ellipse, text and group. Match Attributes with a group and a text, undo, redo. A click on a handle in Move, Rotate and Match Attributes. Save Options and a restart. Dimensions with open arrows and slashes, also of an angle. Menus at 640 x 480. DXF test files: the same result as before. Polygons: corners exact to 4 decimals in an exported DXF file. A locked layer stays locked after save and open, and after export and import of a DXF file.

Not tested: 386 and real PC.

## 2027-01-02, step 13: parts, circles and arcs, grid in real sizes, dimension settings

Written by AI (Claude), not yet reviewed by a person.

- Draw menu, Insert Part: select a scrapbook and a part in it, with a picture. Options: which corner or side of the part goes to the point, scale of the part, and "Keep Real Size" for a part that was drawn in another scale. The clipboard of the user does not change.
- Draw menu: Circle by Diameter, Circle by Three Points, Arc From Center, Ellipse. The Point field reads a diameter, a radius, half of an axis, or the angle of an arc.
- Circle and arc commands show the new outline while the pointer moves.
- Grid dialog: the distance is a real size in the unit of the drawing. Each form of the Point field is possible, for example 6" or 1/2. If the lines are too near on the screen, only some of them are drawn: each 2nd, 5th, 10th and so on, for inches and feet each 2nd, 4th, 8th. The pointer still snaps to all.
- Measure menu, Dimension Settings: filled arrows, open arrows or slashes, their size, horizontal text, and the unit after the number. Save Options keeps them.
- Mirror: text stays readable, also in groups and dimensions.
- Keys for frequent commands, all with Shift+Ctrl: L CAD Line, N Connected Lines, R Rectangle, C Circle, A Arc, M Move, K Copy, T Trim, E Extend, F Fillet, G Offset, S Stretch, D Distance, H and V Horizontal and Vertical Dimension, B Zoom Box, W Zoom to Drawing, Y Zoom Last, P Paste at Point.

Corrected:

- The EC version stopped after an error while a file was read, because VMClose got a wrong flag.
- The key for Ortho (Shift+Ctrl+O) had no effect. Each object with a key, and all its parents, need GA_KBD_SEARCH_PATH.

Design: our own Grid dialog replaces RulerGridControl. The controller only knows sizes on the paper, and the system stops if its distance field is switched off. The switches of the Options menu share one message, and the units dialog has one message, which gives space in dgroup (1008 of 1024).

Build: EC and NC, 0 warnings, 0 errors. lint: no findings.

Tested in Basebox, EC: all new commands in inches, grid and units also in millimeters at 1:50, undo and redo of a mirrored dimension, corner of an inserted part exact to 3 decimals. NC: the same commands, and import and export of the DXF test files with the same result as before.

Not tested: 386 and real PC.

## 2027-01-02, step 12: layers, fractions, snap, live sizes

Written by AI (Claude), not yet reviewed by a person. The functions follow the command list of AutoSketch 2.1.

- Options menu, Set Origin: click the new zero point, or type it. Rulers and coordinates follow, the objects do not move.
- Options menu, Length and Angle: while a command waits for the next point, the status line shows the length and the angle from the last point. Windows and rectangles show width and height. X and Y come back after the command.
- Object Snap: Tangent. Intersection, Perpendicular and Nearest Point now also work with circles and arcs.
- With a CAD tool the cross-hair and the coordinates show the snapped point before the click.
- Layers dialog: Rename Layer, Delete Layer, Lock or Unlock, and Use Current Line. An object on a locked layer is visible, and snap and edges for Trim work, but commands cannot change it. Use Current Line gives a layer the color, width and type of new lines, and its objects change too.
- Units and Scale: inches with fractions (3 1/2") and feet and inches (5'-3 1/2"), smallest fraction 1/8, 1/16 or 1/64. Coordinates, measure, dimensions and rulers use them. The Point field reads fractions with each unit: 1/2, 3 1/2, 5'-3 1/2".
- DXF import and export keep locked layers.

Corrected:

- After a return to the layer Normal, new shapes were filled with black. New drawings have a first layer without area. Drawings of an earlier step keep the error.
- Hide or Show did not remove the selection. Delete then also deleted hidden objects.
- Stretch changed objects on hidden layers.

Design: the snap index now has the curves of the objects, not the straight sides, and the assembler loop goes through these. Only curves at the pointer are kept, thus long diagonal lines and large circles do not use the space of others. The messages of the layer controller and of the body are one message each, which gives 48 free bytes in dgroup (976 of 1024).

Build: EC and NC, 0 warnings, 0 errors. lint: no findings. Host tests: units, geom and dxf without errors. Each fraction that the program writes can be read again.

Tested in Basebox, EC: all new functions in inches, lengths and angles in millimeters, tangent against the calculated value, delete of a used, the first and an empty layer, a new layer in the place of a deleted one, undo after that, import and export of the DXF test files (the same result as before, EC and NC).

Not tested: NC for the new commands, 386 and real PC.

## 2027-01-02, step 11: DXF import

Written by AI (Claude), not yet reviewed by a person.

- File menu, Import DXF: reads text files of R12 and later versions into the active drawing. Lines, circles, arcs, ellipses, polylines with arcs, leaders, text, text with more than one line, blocks with arrays, attributes, dimensions, and the outline of solids. With layers, colors, line types, and hidden layers.
- One object of the file is one object in the drawing. A block, a polyline or a dimension is a group.
- If the drawing is empty, the unit comes from the file, and GeoSketch selects the largest usual scale that fits on the page. The coordinates of the file stay the same.

Speed: 4000 lines took 60 seconds with the normal library messages and take 11 seconds now (Basebox, NC). The time now grows in proportion to the number of objects. Reasons: MSG_GB_ADD_GROBJ goes through all objects to find the last one, and MSG_GO_INITIALIZE sets attributes that the import replaced. See CadBodyAddLast and CadDrawStartObject.

Corrected:

- Export DXF: if the origin is far away from the page, all coordinates were the same number.

Build: EC and NC, 0 warnings, 0 errors. lint: no findings. Host tests: no errors.

Tested in Basebox: files made with the program ezdxf, versions R12 and 2010, import and then export. All lines, circles and arcs are equal (difference less than 0.5 mm at 1:25). Undo of a new line and of Delete after the import. Save, restart of GEOS, open: the same geometry. Files that are empty, binary, cut off, or that have a block in itself: a message, no stop.

Not tested: files from AutoCAD or another CAD program, 386 and real PC.

## 2027-01-02, step 10: objects in groups, DXF export

Written by AI (Claude), not yet reviewed by a person.

- Snap, Properties, all measure and dimension commands, and the edges of Trim and Extend now work with objects in groups, also if a group is in a group, turned or scaled.
- File menu, Export DXF: writes the drawing for other CAD programs, version R12. Lines, rectangles, circles, arcs, ellipses, arrowheads and text, with layers, colors and line types. The sizes are the real sizes in the unit of the drawing.

Corrected:

- The EC version stopped when a document opened, if the program had more than 30 source files. The cause is glue, see KNOWN_ISSUES. local.mk now has -os, and Tests/dgroup.sh checks the geodes.

Build: EC and NC, 0 warnings, 0 errors. lint: no findings. Host tests: Tests/dxf.sh, Tests/dgroup.sh.

Tested in Basebox, EC and NC: export with inches and millimeters, turned group, dimension with arrows, ellipse, text, replace a file. The files of EC and NC are the same. The program ezdxf reads them without errors, and the coordinates are correct to 4 decimal places.

Not tested: AutoCAD or another CAD program, 386 and real PC.

## 2027-01-02, step 9: draw, measure, dimensions, zoom, paste

Written by AI (Claude), not yet reviewed by a person. The functions follow the command list of AutoSketch 2.1.

New menus Draw and Measure:

- Draw: CAD Line, Connected Lines, Rectangle, Circle (center, then point or radius), Arc (three points), Polygon (3 to 32 sides, see Polygon Settings).
- Measure: Distance, Angle, Area with perimeter, Point, Properties of an object.
- Dimensions: horizontal, vertical, aligned, angle, radius, diameter, and a leader. The values are real sizes in the unit of the drawing. Each dimension is a group of normal lines and a text.

New in the other menus:

- View: Zoom Box, Zoom Last, Zoom to Drawing. The other zoom commands are from the system controller.
- Edit: Paste at Point. The center of the objects goes to the point, which can be typed. With this command a scrapbook is a library of parts.

Corrected:

- The shortcuts of the File, Edit, View, Text and Arrange menus did not work, because these menus were not in the search path (GA_KBD_SEARCH_PATH).
- On a screen with 640x480 the window was too wide. The status line is now narrower.
- Short vectors gave directions that were not exact.

Build: EC and NC, 0 warnings, 0 errors. lint: no findings.

Tested in Basebox, EC and NC: each new command. Distance, angle, area, perimeter and dimensions against known values, in inches and in millimeters. Undo and redo of a dimension and of Paste at Point, then another change. A typed paste position outside of the window. Zoom commands from 18% to 800%. Window with 640x480.

Not tested: 386 and real PC.

## 2027-01-01, step 8: scale, arrays, page, print, trim and fillet

Written by AI (Claude), not yet reviewed by a person. The functions follow the command list of AutoSketch 2.1. The texts, pictures and code of AutoSketch are not used.

New in the menu Modify:

- Scale: base point, then a factor (0.5), or a reference point and a new point.
- Box Array and Ring Array. The numbers of copies are in Array Settings.
- Trim: click the part to remove. All visible objects are cutting edges. Extend: click near the end.
- Break: two points. On a circle the part counterclockwise from the first point goes away.
- Fillet and Chamfer: type a size, then click two objects. The size 0 makes a sharp corner. Fillet also joins circles and arcs.
- Offset: click an object, then give a point or a distance.
- Stretch: a window, then a base point and a target. Line ends in the window move, and objects that are fully in the window.
- Explode: a rectangle becomes four lines. For groups there is Ungroup.

New in the other menus:

- Options: ortho, and a switch for each type of object snap (end, middle, center, quadrant, intersection, perpendicular, nearest).
- File: Page Setup and Print, with the controllers of the system. Text, Arrange (Depth, Align and Distribute, Group), area patterns and arcs: also controllers of the system. There is only UI for them, no new code.

Changed:

- New objects have no area, only an outline.
- CAD Line, Move and all other commands are one class, CadToolClass. The data word of the tool item is the command. UI/strings.goc has the table with the points, names and prompts.
- Two routines are in assembly language for the 386 and later: CADMULDIV (a * b / c with 64 bits between) and CADSEGMENTSCAN (search in the snap index). Folder Fast.
- Geom/cadcurve has lines and circles for the edit commands. It has no GEOS calls and is tested on the host.

Build: EC and NC, 0 warnings, 0 errors. lint: no findings. Largest code resource 5.1 KB (NC) and 8.4 KB (EC).

Errors that the tests found, corrected:

- The array dialog was in a different .goc file than its parent. GOC does not link this, and the menu stopped the EC version.
- Directions within 0.0008 degrees of an axis had an overflow (found by Tests/units.sh).
- ObjCompProcessChildren in C does not lock the parent. After a typed point the EC version stopped.
- ObjIsObjectInClass needs a locked object. Explode stopped the EC version.
- Attributes of a new object made undo actions before the object was in the drawing. After an undo the next change stopped the system. Undo is now ignored until the object is complete.
- New objects had gaps where the handles of a selected object were.

Exactness (Tests/geom.sh, 400000 random pairs, compared with double precision): intersections of lines and circles 61 / 65536 point (0.0003 mm) or better, angles 0.5 / 10000 degree.

Tested in Basebox, EC and NC:

- Each command above, with clicks and with typed points, and the messages for wrong input.
- Undo, redo, and a new change after an undo, for Fillet, Offset and Trim. Undo of Scale and the arrays.
- Page Setup with a landscape page. Print to a PDF file: the positions are exact at 1:1.
- Snap to intersection and middle.

Not tested: 386 and real PC, print on paper, snap to quadrant, perpendicular, nearest and center, rotated or mirrored arcs in Trim, many objects.

## 2027-01-01, step 7: rotate and mirror

Written by AI (Claude), not yet reviewed by a person.

New:

- Tool Rotate: select objects, then give the center and a direction. Type @1<30 for 30 degrees counterclockwise, or click the direction.
- Tool Mirror: select objects, then give two points of the mirror line. The objects stay, and a mirrored copy is made.
- All selected objects turn around the same point, and the frame shows the result before the second point. Each action is one undo action.
- Menu Transform with the Flip and Rotate controllers of the GrObj library, as in GeoDraw. They turn each object around its own center. There is no new code for them.

Changed:

- Move, Copy, Rotate and Mirror are one class, CadMoveToolClass. The data word of the tool item selects the mode, the same as for the tools of the library. CadCopyToolClass is removed.
- The library does the work: MSG_GO_MOVE, MSG_GO_TRANSFORM and MSG_GB_CLONE_SELECTED_GROBJS. Only the matrix is calculated here, with the fixed-point routines of the kernel.

Build: EC and NC, 0 warnings, 0 errors. Largest code resource 4.0 KB (NC) and 5.7 KB (EC). dgroup without stack is 1008 bytes, the same as before.

Error that a compiler warning found, corrected: WWFixedAsDWord has no sign. Comparisons with 0 and shifts to the right gave a wrong matrix for directions to the left and up.

Exactness: turns of 90, 180 and 270 degrees are exact. A model of the kernel arithmetic with 400000 random directions gives a largest error of 1.1 / 65536 for a matrix element. This is the resolution of TransMatrix.

Tested in Basebox, EC and NC:

- Rotate by 90, 30, 135, -30 and -60 degrees, mirror at a vertical line and at a sloped line. The results agree with the calculated positions.
- Lines, rectangle, circle and text, undo, name in the Edit menu, message if the objects would be outside of the page.
- Object snap to the ends of rotated lines. The EC version compares the snap index with a full search.
- Move and Copy again, the Flip and Rotate menus, save, close and open.
- 640x480: the tools are in two columns and all are visible.

Not tested: 386 and real PC, many objects, Custom Rotate, redo of Mirror (redo of Copy and Rotate is tested). The speed test did not run again.

## 2027-01-01, step 6: move and copy

Written by AI (Claude), not yet reviewed by a person.

New:

- Tools Move and Copy. Select objects, then give a base point and a target point. Click the points (with object snap) or type them, for example @50;-20.
- If nothing is selected, a click or a drag in the tool selects objects, the same as with the pointer.
- The rubber band also shows a frame with the size of the selected objects.
- Move and Copy are one undo action each, also for many objects. After the action nothing is selected, so that the next objects can be selected.
- Esc removes the base point. A second Esc removes the selection.
- A message appears if all objects would be outside of the page, or if a point is typed and nothing is selected.

Build: EC and NC, 0 warnings, 0 errors. Largest code resource 4.0 KB (NC) and 5.7 KB (EC). dgroup without stack is 1008 bytes, the limit is 1024.

Error that the tests found, corrected: Undo was not possible after Move and Copy. The selection was removed after the end of the undo chain. This suspends the body, which starts a new chain and removes the old one.

Tested in Basebox, EC and NC:

- Typed and clicked points, one and more objects, lines, rectangle, circle and text, selection with click and frame.
- Undo of both tools, redo of both tools, names in the Edit menu.
- Both messages, Esc in both steps, copy of copies, two drawings, save, close and open, millimeters and inches.

Not tested: 386 and real PC, groups (there is no Group command yet), many objects. The speed test did not run again.

## 2027-01-01, step 5: numeric input

Written by AI (Claude), not yet reviewed by a person.

New:

- Field Point in the status line. With the tool CAD Line, type a point instead of a click, then Enter. Forms: 5;27 and @8;4 and 7<30 and @7<30 and @, with units such as 2.5cm or 5'6". Clicks and typed points can be mixed.
- It is not necessary to click the field: the first digit, sign or @ goes there.
- Esc clears the field and stops the line, also without numeric input.
- A wrong text stays in the field, so that the user can correct it. The started line also stays.
- The CAD tools use one message for a click and for a typed point.

Build: EC and NC, 0 warnings, 0 errors. Largest code resource 4.0 KB (NC) and 5.7 KB (EC), dgroup without stack 0.9 KB.

Host test: Tests/units.sh now also tests the text of a point. 1 million random angles against the C library, the largest error is less than 1/65536 point. 27 wrong texts are refused. 3 million random texts with the address sanitizer. 0 errors.

Errors that the tests found, corrected:

- TRUE is -1 in GEOS. A sum with a Boolean counted the decimal places down, and 20,5 mm was drawn at 17 mm. The host test used TRUE as 1 and did not find it. It now uses the value of geos.h.
- An empty decimal separator in GEOS.INI made the code read after the end of the text.

Tested in Basebox with the German keyboard, EC and NC:

- Rectangle from @ and angles, inches, mm with decimal comma, m at 1:50, other units in the input.
- Both error messages and the correction of the text.
- 4 points with 10 ms for each key: nothing is lost.
- @ with AltGr, number keys at the right side with Num Lock, click into the field.
- Digits in a text object still go to the text. The field is disabled for other tools and without a drawing.
- Undo, Esc, close with a started line, two drawings with their own last points, save, close and open.

Not tested: 386 and real PC, smart quotes in the input (only in the host test). The speed test did not run again: the code for a mouse move is the same.

## 2027-01-01, step 4: units and scale

Written by AI (Claude), not yet reviewed by a person.

New:

- Options, Units and Scale: mm, cm, m, in or ft, a scale from 1:10000 to 10000:1, 0 to 3 decimal places. Each drawing has its own setting. It replaces the menu Ruler Units.
- Status line below the drawing: real coordinates of the pointer, unit and scale of the active drawing. It also works when the cross-hair is off.
- The rulers show real sizes. Zero is the lower left corner of the page and Y goes up, also for the grid.
- A new drawing uses mm and a grid of 5 mm, or in and a grid of 1/4 inch if GEOS is set to US units.
- Speed test: new lines "coordinates" (display for one mouse event) and "units only" (calculation alone).
- Tests/units.sh: host test of the calculation.

ATTENTION: the document protocol is now 2.0. Drawings of earlier versions are refused with a message.

Build: EC and NC, 0 warnings, 0 errors. Largest code resource 4.0 KB (NC) and 5.7 KB (EC), dgroup without stack 0.8 KB.

Host test: more than 6 million random conversions against 128 bit integers, with limits and overflow, 0 errors.

Tested in Basebox with the EC version:

- All five units, scales 1:1, 1:20, 1:48, 1:50, 1:150 and 1:10000. The values were compared with the calculated position.
- Zoom in and out, scroll: the labels are the same as after a full redraw.
- Save, close, open: units and line are the same. A file with protocol 1.0 is refused.
- Two drawings with different units side by side: the status line follows the active one.
- Dialog: Cancel changes nothing, 0 becomes 1, 99999 becomes 10000.
- Guidelines at 2 inches in both directions, CAD Line with snap, GEOS with metric setting.
- NC: units, line, save, close and open. Speed test up to 100 objects.

Speed (Basebox, NC): "coordinates" 0.7 ms for each mouse event, the cross-hair needs 1.3 ms. Scroll line of an empty page is the same as before (24 ms), scroll page is 26 ms (before: 21 ms). Other emulators ran at the same time, thus the small difference is not certain.

Not tested: 386 and real PC, scale with a larger left number, printers with other page sizes.


## 2027-01-01, new name: GeoSketch

The program was GeoDesigner until now. Another developer makes a UI designer with this name.

- New: folder Appl/GeoSketch, geode gsketch, main header gsketch.goh, tokens GSKN and GSKD, category "gsketch" in GEOS.INI.
- ATTENTION: GeoSketch does not open drawings of GeoDesigner, because the document token is different. The saved options start again with the defaults.
- Delete GEODESIG.GEO on the test PC.

## 2027-01-01, step 3: index by area for object snap

Written by AI (Claude), not yet reviewed by a person.

New:

- Object snap uses an index (Snap/snapidx). Its time no longer grows with the number of objects. How and results: DESIGN.md 0.12.
- Speed test: new lines "snap index" (make the index), "walk objects" and "walk handles" (look at all objects, nothing to draw).

Build: EC and NC, 0 warnings, 0 errors. Largest code resource 3.8 KB (NC) and 5.3 KB (EC), dgroup without stack 0.7 KB.

Tested in Basebox with the EC version. It compares each snap with a search in all objects:

- Line, CAD Line, move, resize, delete, paste. Undo and redo of CAD Line, move, resize (only undo) and delete.
- Move to another layer, hide and show this layer.
- Save, close, open, resize and undo. Close of an opened drawing without a change does not ask to save.
- Two drawings: change between them, edit both, close one.
- 2000 objects at three zoom factors, the pointer moved over the full drawing.
- Counter-test: a version that ignores the changes stops with a fatal error, thus the comparison works.

Other tests: speed test complete up to 2000 objects (EC and NC). NC on 86Box 386DX-25 up to 500 objects, with two kernels.

Not tested: rotate, group and ungroup, Paste from another program, low memory, more than 51200 points.

Error corrected in this step:

- After the speed test a part of the window had other line widths than the rest.

## 2027-01-01, step 2: thin lines on the screen

Written by AI (Claude), not yet reviewed by a person.

New:

- Options, Thin Lines on Screen (View/thinline): all lines are 1 pixel wide on the screen. Save Options stores the setting. Why and how: DESIGN.md 0.11.
- Speed test: new variant "GrThin", the GrObj objects in this mode.

Build: EC and NC, 0 warnings, 0 errors. Largest code resource 3.5 KB (NC) and 4.9 KB (EC), dgroup without stack 0.7 KB.

Tested in Basebox:

- EC: lines, rectangle and ellipse at high zoom, mode on and off. After on and off the picture is the same, 0 pixels differ.
- EC: a line that was drawn in this mode, a colored line, and a copied and pasted line. All have the real width when the mode is off.
- EC: saved while the mode was on. After a restart of GEOS with the mode off, the file has the real widths.
- NC: two drawings side by side, both change. Save Options writes the setting.
- EC and NC: speed test complete up to 2000 objects.
- NC on 86Box 386DX-25: speed test up to 500 objects, with two kernels.

Not tested: print and export (not built yet), lines with arrowheads, dashed lines, groups, curves.

Error corrected in this step:

- A new filled object painted over the cross-hair, and a line in the inverted color stayed in the object. The cross-hair is now removed before a single object is drawn.

## 2027-01-01, step 1: speed test and cross-hair

Written by AI (Claude), not yet reviewed by a person.

New:

- Cross-hair from ruler to ruler (View/crosshr). Options, Cross-Hair switches it, Save Options stores the setting. It is hidden while a text is edited.
- Options, Speed Test (Speed/speed), only for development. Results and conclusions: DESIGN.md 0.10.

Build: EC and NC, 0 warnings, 0 errors. Largest code resource 3.4 KB (NC) and 4.8 KB (EC), dgroup without stack 0.6 KB.

Tested:

- EC, Basebox, 800x600, 64K colors: 48 moves and 6 scrolls at two zoom factors, then a pixel comparison: 0 pixels differ. Cross-hair off and on, Save Options writes the setting, and the next start reads it. Two drawings side by side: the cross-hair is only in the drawing with the pointer. New text and edit of an existing text leave no remains.
- EC: the speed test runs to the end. It refuses a drawing with objects. Closing the drawing during the test is safe, and a new test starts after that.
- NC on a pure NC system, 86Box 386DX-25 with the S3 driver, 1024x768, 256 colors: new drawing, cross-hair, speed test up to 500 objects.
- The pictures of the variants "GrObj" and "list" differ in 22 pixels of one view.
- Speed test by Thomas Hass with the S3 driver, 800x600, 64K colors, engine on and off: complete up to 2000 objects.

Not tested: a system with another specific UI.

Errors found and corrected in this step:

- The cross-hair was moved by the position of the window on the screen.
- A new text box painted over the cross-hair, and its remains stayed.
- The first speed test compared filled GrObj ellipses with outlines in the list.

## 2027-01-01, step 0: skeleton

Written by AI (Claude), not yet reviewed by a person.

New:

- Name: GeoDesigner, geode geodesig, tokens GDSN and GDSD. The first draft had the name GeoCAD.
- Document with one page, rulers in centimeters and a 5 mm grid: create, save, close, open.
- All object tools of GeoDraw.
- CAD Line tool in Object Tools: click the start, click the end.
- Object snap to the end points of lines, for all tools. It also works when the grid snap is off.
- Layers: new, make current, move the selection, hide and show. Dialog and toolbar list.

Build: EC and NC, 0 warnings, 0 errors. The largest resource is document_TEXT with 2.8 KB (EC).

Tested in Basebox, EC version with Swat attached, unless noted:

- CAD Line: rubber band, undo and redo. No remains after a tool change, a zoom, or a close of the document with an active band.
- End point snap with grid snap off: CAD Line, line, rectangle, polyline, resize of a line. The Grid dialog shows the real setting.
- Layer stays on a line after a color change. Hide and show of this layer.
- Hidden layer after save, close and open. The file also opens after a restart of GEOS.
- Copy and paste into a new document: the layer comes with the object.
- Undo after "Move Selection Here".
- Messages: layer exists, current layer cannot be hidden.
- NC version (on an EC system): new document, CAD Line with snap, Customize Tool Bars, About, exit.

Not tested: an NC system, other specific UIs than Motif, German version, slow machines, many objects, state file, printing. The test list in DESIGN.md section 9 (selection, focus, rotation, depth, Shift and Ctrl) was not run.

Errors found and corrected in this step:

- Fatal error for each new document: the C stub of ElementArrayUsedIndexToToken does not accept a null callback.
- Undo was disabled after CAD Line: the undo chain had no name.
- Pixels of the rubber band stayed: the line end type was not set, and a butt cap makes the line one pixel shorter.
- The layer list did not change after Paste.
