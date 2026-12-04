10 REM Life: Conway's Game of Life on the PICO9918 from BAZ BASIC.
20 REM 32 x 24 cells, four to each 8 x 8 tile of Graphics I, with a
30 REM dead edge. R starts again from a new random field, Q quits
40 DEF CALL vi = ROM 3: DEF CALL gl = ROM 17
50 DEF CALL vr = "PICO", 3, 8: DEF CALL vf = "PICO", 3, 9: DEF CALL vw = "PICO", 3, 10
60 REM A field is a row of s% cells for each line, with a dead cell
70 REM at each end and a dead line above and below. a% holds two
80 REM fields of nn% cells: this generation at f%, the next at nf%
90 w% = 32: h% = 24: s% = w% + 2: z% = s% + s%: p% = s% - 1: q% = s% + 1: o% = z% + 1
100 wt% = w% / 2: ht% = h% / 2: nn% = s% * (h% + 2)
110 DIM a%(nn% + nn%), u%(ht%), v%(ht% + ht%)
120 REM Graphics I, sprites off: patterns at 0, colours at &H2000,
130 REM and two screens of names, at &H1800 and &H1C00
140 CALL vi, b = 1: FOR i% = 0 TO 7: READ v%: CALL vr, b = i%, a = v%: NEXT
150 DATA 0, 192, 6, 128, 0, 54, 7, 1
160 CALL vf, hl = 0, de = 16384, a = 0: CALL vf, hl = 6912, de = 1, a = 208
170 g$ = "12345678": FOR c% = 32 TO 90: CALL gl, b = c%, hl = g$: CALL vw, hl = 256 + 8 * (c% - 32), de = g$, bc = 8: NEXT
180 REM Characters 0 to 15 are the tiles: bit 0 the top left cell, 1
190 REM the top right, 2 the bottom left, 3 the bottom right. 16 is
200 REM the wall. Text white, cells yellow, the wall blue
210 c$ = "": FOR c% = 0 TO 15: t% = (c% AND 1) * 224 + (c% AND 2) * 7: d% = (c% AND 4) * 56 + (c% AND 8) * 7 / 4
220 c$ = c$ + CHR$(t%) + CHR$(t%) + CHR$(t%) + CHR$(0) + CHR$(d%) + CHR$(d%) + CHR$(d%) + CHR$(0): NEXT
230 CALL vw, hl = 0, de = c$, bc = 128: CALL vf, hl = 128, de = 8, a = 255
240 CALL vf, hl = 8192, de = 32, a = 241: CALL vf, hl = 8192, de = 2, a = 177: CALL vf, hl = 8194, de = 1, a = 68
250 x% = INT((32 - wt%) / 2): e% = INT((24 - ht%) / 2)
260 FOR sb = 6144 TO 7168 STEP 1024: CALL vf, hl = sb, de = 768, a = 32
270 FOR y% = e% - 1 TO e% + ht%: CALL vf, hl = sb + 32 * y% + x% - 1, de = wt% + 2, a = 16: NEXT y%
280 t$ = "CONWAY'S LIFE": CALL vw, hl = sb + 64 + 16 - INT(LEN(t$) / 2), de = t$, bc = LEN(t$)
290 t$ = "R NEW FIELD   Q QUIT": CALL vw, hl = sb + 672 + 16 - INT(LEN(t$) / 2), de = t$, bc = LEN(t$): NEXT sb
300 REM Each tile line's address for port 191: the low byte in u%,
310 REM then the high byte, with bit 6 set for writing, in v% for the
320 REM first screen and ht% on for the second. Each byte to port 190
330 REM goes to the next character. cn% is the counter's place
340 FOR y% = 1 TO ht%: g = 6144 + 32 * (e% + y% - 1) + x%: u%(y%) = g AND 255: v%(y%) = INT(g / 256) + 64: v%(y% + ht%) = v%(y%) + 4: NEXT
350 cn% = 6144 + 32 * (e% + ht% + 1) + x%
360 REM A random field at f% = 0, drawn as it is made on the first
370 REM screen. k% starts a tile line's top cell line, j% is each
380 REM tile's top right cell. A cell is the AND of a bit from each
390 REM half of a random byte, so about one in four lives
400 CALL vr, b = 2, a = 6: g% = 0: f% = 0: FOR y% = 1 TO ht%: OUT 191, u%(y%): OUT 191, v%(y%): k% = (y% + y% - 1) * s%
410 FOR j% = k% + 2 TO k% + w% STEP 2: r% = RND(1) * 256: c% = r% \ 16: c% = c% AND r%: a%(j% - 1) = c% AND 1: d% = c% \ 2: a%(j%) = d% AND 1
420 d% = d% \ 2: a%(j% + p%) = d% AND 1: a%(j% + s%) = c% \ 8: OUT 190, c%: NEXT j%: NEXT y%
430 REM The next generation, a tile at a time, drawn on the screen not
440 REM shown and then shown. la%, ma%, xa% and ra% sum each column
450 REM over the tile's two cell lines and the line above: left of
460 REM the tile, its left, its right, right of it; lb% to rb% with
470 REM the line below instead. t% counts a cell and its eight
480 REM neighbours: 3, it lives; 4, it stays. c% gathers the tile
490 REM from its bottom right cell. dd% and w1% to w4% reach the next
500 REM field; sh% picks its screen's v%, cg% is its counter's place
505 REM and fr% register 2 to show it. k% runs on by two cell lines
510 nf% = nn% - f%: dd% = nf% - f%: w1% = dd% - 1: w3% = p% + dd%: w4% = s% + dd%: k% = f% - s%: sh% = ht%: cg% = cn% + 1024: fr% = 7: IF nf% = 0 THEN sh% = 0: cg% = cn%: fr% = 6
520 FOR y% = 1 TO ht%: OUT 191, u%(y%): OUT 191, v%(y% + sh%): k% = k% + z%
530 d% = a%(k% + 1) + a%(k% + q%): ma% = d% + a%(k% - p%): mb% = d% + a%(k% + o%): la% = 0: lb% = 0
540 FOR j% = k% + 2 TO k% + w% STEP 2: d% = a%(j%) + a%(j% + s%): xa% = d% + a%(j% - s%): xb% = d% + a%(j% + z%)
550 d% = a%(j% + 1) + a%(j% + q%): ra% = d% + a%(j% - p%): rb% = d% + a%(j% + o%)
560 t% = mb% + xb% + rb%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j% + s%)
570 a%(j% + w4%) = n%: c% = n%: t% = lb% + mb% + xb%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j% + p%)
580 a%(j% + w3%) = n%: c% = c% + c% + n%: t% = ma% + xa% + ra%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j%)
590 a%(j% + dd%) = n%: c% = c% + c% + n%: t% = la% + ma% + xa%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j% - 1)
600 a%(j% + w1%) = n%: c% = c% + c% + n%: OUT 190, c%: la% = xa%: ma% = ra%: lb% = xb%: mb% = rb%: NEXT j%: NEXT y%
610 REM Count the generation, show its screen and read a key
620 f% = nf%: g% = g% + 1: t$ = "GENERATION" + STR$(g%): CALL vw, hl = cg%, de = t$, bc = LEN(t$): CALL vr, b = 2, a = fr%
630 k$ = INKEY$: IF k$ = "Q" OR k$ = "q" THEN 660
640 IF k$ = "R" OR k$ = "r" THEN 400
650 GOTO 510
660 CALL vi, b = 0: PRINT g%; "GENERATIONS": END
