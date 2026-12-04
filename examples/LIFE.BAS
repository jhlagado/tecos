10 REM Life: Conway's Game of Life on the PICO9918 from BAZ BASIC
20 REM A field of 32 x 24 cells, four to each 8 x 8 tile of
30 REM Graphics I, two across and two down, with a dead edge. R
40 REM starts again from a new random field, Q quits
50 REM The video service claims the screen, the glyph service
60 REM gives each character's rows, and the PICO console sets VDP
70 REM registers, fills VRAM and copies RAM to VRAM
80 DEF CALL vi = ROM 3: DEF CALL gl = ROM 17
90 DEF CALL vr = "PICO", 3, 8: DEF CALL vf = "PICO", 3, 9: DEF CALL vw = "PICO", 3, 10
100 REM The field is a row of s% cells for each line, with a dead
110 REM cell at each end and a dead line above and below, so
120 REM that every cell has eight neighbours. a% and b% take
130 REM turns as this generation and the next. The screen shows
140 REM wt% x ht% tiles
150 w% = 32: h% = 24: s% = w% + 2: z% = s% + s%: p% = s% - 1: q% = s% + 1: o% = z% + 1
160 wt% = w% / 2: ht% = h% / 2
170 DIM a%(s% * (h% + 2)), b%(s% * (h% + 2)), u%(ht%), v%(ht%)
180 CALL vi, b = 1
190 REM Graphics I: names at &H1800, colours &H2000, patterns at
200 REM 0, sprites off. A second screen of names at &H1C00 has
205 REM the same wall and text: each generation is drawn on the
207 REM screen not shown, and then shown, register 2 choosing
210 FOR i% = 0 TO 7: READ v%: CALL vr, b = i%, a = v%: NEXT
220 DATA 0, 192, 6, 128, 0, 54, 7, 1
230 CALL vf, hl = 0, de = 16384, a = 0: CALL vf, hl = 6912, de = 1, a = 208
240 g$ = "12345678": FOR c% = 32 TO 90: CALL gl, b = c%, hl = g$: CALL vw, hl = 256 + 8 * (c% - 32), de = g$, bc = 8: NEXT
250 REM Characters 0 to 15 are the tiles: bit 0 lights the top
260 REM left cell, bit 1 the top right, bit 2 the bottom left and
270 REM bit 3 the bottom right, each cell 3 x 3 dots. Character 16
280 REM is the wall: text white, cells yellow, the wall blue
290 c$ = "": FOR c% = 0 TO 15: t% = (c% AND 1) * 224 + (c% AND 2) * 7: d% = (c% AND 4) * 56 + (c% AND 8) * 7 / 4
300 c$ = c$ + CHR$(t%) + CHR$(t%) + CHR$(t%) + CHR$(0) + CHR$(d%) + CHR$(d%) + CHR$(d%) + CHR$(0): NEXT
310 CALL vw, hl = 0, de = c$, bc = 128: CALL vf, hl = 128, de = 8, a = 255
320 CALL vf, hl = 8192, de = 32, a = 241
330 CALL vf, hl = 8192, de = 2, a = 177: CALL vf, hl = 8194, de = 1, a = 68
340 CALL vf, hl = 6144, de = 768, a = 32: CALL vf, hl = 7168, de = 768, a = 32
350 x% = INT((32 - wt%) / 2): e% = INT((24 - ht%) / 2)
360 FOR y% = e% - 1 TO e% + ht%: g = 6144 + 32 * y% + x% - 1: CALL vf, hl = g, de = wt% + 2, a = 16: CALL vf, hl = g + 1024, de = wt% + 2, a = 16: NEXT
370 t$ = "CONWAY'S LIFE": g = 6144 + 32 * 2 + 16 - INT(LEN(t$) / 2): CALL vw, hl = g, de = t$, bc = LEN(t$): CALL vw, hl = g + 1024, de = t$, bc = LEN(t$)
380 t$ = "R NEW FIELD   Q QUIT": g = 6144 + 32 * 21 + 16 - INT(LEN(t$) / 2): CALL vw, hl = g, de = t$, bc = LEN(t$): CALL vw, hl = g + 1024, de = t$, bc = LEN(t$)
390 n = 6144 + 32 * (e% + ht% + 1) + x%
400 REM Each tile line's VRAM address on the first screen, low
410 REM byte then high byte with bit 6 set for writing; the
415 REM second screen's high byte is 4 more. Port 191 takes the
420 REM address, and each byte to port 190 goes to the next
425 REM character
430 FOR y% = 1 TO ht%: g = 6144 + 32 * (e% + y% - 1) + x%: u%(y%) = g AND 255: v%(y%) = INT(g / 256) + 64: NEXT
440 REM A random field on the first screen, shown as it is made.
450 REM k% is the start of a tile line's top cell line, and j% the
460 REM right top cell of each tile. Each cell is the AND of a bit
465 REM from each half of a random byte, so about one cell in four
467 REM is alive
470 CALL vr, b = 2, a = 6: g% = 0: FOR y% = 1 TO ht%: OUT 191, u%(y%): OUT 191, v%(y%): k% = (y% + y% - 1) * s%
480 FOR j% = k% + 2 TO k% + w% STEP 2: r% = RND(1) * 256: c% = r% \ 16: c% = c% AND r%: a%(j% - 1) = c% AND 1: d% = c% \ 2: a%(j%) = d% AND 1
490 d% = d% \ 2: a%(j% + p%) = d% AND 1: a%(j% + s%) = c% \ 8: OUT 190, c%: NEXT j%: NEXT y%
500 REM The next generation from a% into b%, a tile at a time,
510 REM on the second screen. Each column's sum over the two cell
520 REM lines and the line above is in la%, ma%, xa% and ra%, left
530 REM of the tile, its left, its right and right of it; the sum
540 REM over the two lines and the line below in lb% to rb%.
550 REM t% counts a cell and its eight neighbours: with t% = 3 it
560 REM lives, with t% = 4 it stays as it is. c% gathers the tile
570 REM from the bottom right cell to the top left
580 FOR y% = 1 TO ht%: OUT 191, u%(y%): OUT 191, v%(y%) + 4: k% = (y% + y% - 1) * s%
590 d% = a%(k% + 1) + a%(k% + q%): ma% = d% + a%(k% - p%): mb% = d% + a%(k% + o%): la% = 0: lb% = 0
600 FOR j% = k% + 2 TO k% + w% STEP 2: d% = a%(j%) + a%(j% + s%): xa% = d% + a%(j% - s%): xb% = d% + a%(j% + z%)
610 d% = a%(j% + 1) + a%(j% + q%): ra% = d% + a%(j% - p%): rb% = d% + a%(j% + o%)
620 t% = mb% + xb% + rb%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j% + s%)
630 b%(j% + s%) = n%: c% = n%: t% = lb% + mb% + xb%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j% + p%)
640 b%(j% + p%) = n%: c% = c% + c% + n%: t% = ma% + xa% + ra%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j%)
650 b%(j%) = n%: c% = c% + c% + n%: t% = la% + ma% + xa%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j% - 1)
660 b%(j% - 1) = n%: c% = c% + c% + n%: OUT 190, c%: la% = xa%: ma% = ra%: lb% = xb%: mb% = rb%: NEXT j%: NEXT y%
670 m = n + 1024: f% = 7: GOSUB 900: IF k$ = "Q" OR k$ = "q" THEN 1000
680 IF k$ = "R" OR k$ = "r" THEN 470
690 REM The same from b% back into a%, on the first screen
700 FOR y% = 1 TO ht%: OUT 191, u%(y%): OUT 191, v%(y%): k% = (y% + y% - 1) * s%
710 d% = b%(k% + 1) + b%(k% + q%): ma% = d% + b%(k% - p%): mb% = d% + b%(k% + o%): la% = 0: lb% = 0
720 FOR j% = k% + 2 TO k% + w% STEP 2: d% = b%(j%) + b%(j% + s%): xa% = d% + b%(j% - s%): xb% = d% + b%(j% + z%)
730 d% = b%(j% + 1) + b%(j% + q%): ra% = d% + b%(j% - p%): rb% = d% + b%(j% + o%)
740 t% = mb% + xb% + rb%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = b%(j% + s%)
750 a%(j% + s%) = n%: c% = n%: t% = lb% + mb% + xb%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = b%(j% + p%)
760 a%(j% + p%) = n%: c% = c% + c% + n%: t% = ma% + xa% + ra%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = b%(j%)
770 a%(j%) = n%: c% = c% + c% + n%: t% = la% + ma% + xa%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = b%(j% - 1)
780 a%(j% - 1) = n%: c% = c% + c% + n%: OUT 190, c%: la% = xa%: ma% = ra%: lb% = xb%: mb% = rb%: NEXT j%: NEXT y%
790 m = n: f% = 6: GOSUB 900: IF k$ = "Q" OR k$ = "q" THEN 1000
800 IF k$ = "R" OR k$ = "r" THEN 470
810 GOTO 580
900 REM Count the generation under the field at m, show the
905 REM screen just drawn, f% 6 for the first and 7 for the
907 REM second, and read a key
910 g% = g% + 1: t$ = "GENERATION" + STR$(g%): CALL vw, hl = m, de = t$, bc = LEN(t$): CALL vr, b = 2, a = f%
920 k$ = INKEY$: RETURN
1000 CALL vi, b = 0
1010 PRINT g%; "GENERATIONS"
1020 END
