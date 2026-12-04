10 REM Life: Conway's Game of Life on the PICO9918 from BAZ BASIC
20 REM A field of 16 x 12 cells, one cell to each 8 x 8 tile of
30 REM Graphics I, with a dead edge. R starts again from a new
40 REM random field, Q quits
50 REM The video service claims the screen, the glyph service
60 REM gives each character's rows, and the PICO console sets VDP
70 REM registers, fills VRAM and copies RAM to VRAM
80 DEF CALL vi = ROM 3: DEF CALL gl = ROM 17
90 DEF CALL vr = "PICO", 3, 8: DEF CALL vf = "PICO", 3, 9: DEF CALL vw = "PICO", 3, 10
100 REM The field is a row of s% cells for each line, with a dead
110 REM cell at each end and a dead line above and below, so
120 REM that every cell has eight neighbours. a% and b% take
130 REM turns as this generation and the next
140 w% = 16: h% = 12: s% = w% + 2: p% = s% - 1: q% = s% + 1
150 DIM a%(s% * (h% + 2)), b%(s% * (h% + 2)), u%(h%), v%(h%)
160 CALL vi, b = 1
170 REM Graphics I: names at &H1800, colours &H2000, patterns at
180 REM 0, sprites off
190 FOR i% = 0 TO 7: READ v%: CALL vr, b = i%, a = v%: NEXT
200 DATA 0, 192, 6, 128, 0, 54, 7, 1
210 CALL vf, hl = 0, de = 16384, a = 0: CALL vf, hl = 6912, de = 1, a = 208
220 g$ = "12345678": FOR c% = 32 TO 127: CALL gl, b = c%, hl = g$: CALL vw, hl = 256 + 8 * (c% - 32), de = g$, bc = 8: NEXT
230 REM Character 0 is a dead cell, 1 a live one and 8 the wall:
240 REM text white, cells yellow, the wall blue
250 c$ = "": FOR i% = 1 TO 8: READ v%: c$ = c$ + CHR$(v%): NEXT
260 CALL vw, hl = 8, de = c$, bc = 8: CALL vf, hl = 64, de = 8, a = 255
270 DATA 0, 126, 126, 126, 126, 126, 126, 0
280 CALL vf, hl = 8192, de = 32, a = 241
290 CALL vf, hl = 8192, de = 1, a = 177: CALL vf, hl = 8193, de = 1, a = 68
300 CALL vf, hl = 6144, de = 768, a = 32
310 x% = INT((32 - w%) / 2): e% = INT((24 - h%) / 2)
320 FOR y% = e% - 1 TO e% + h%: CALL vf, hl = 6144 + 32 * y% + x% - 1, de = w% + 2, a = 8: NEXT
330 t$ = "CONWAY'S LIFE": CALL vw, hl = 6144 + 32 * 2 + 16 - INT(LEN(t$) / 2), de = t$, bc = LEN(t$)
340 t$ = "R NEW FIELD   Q QUIT": CALL vw, hl = 6144 + 32 * 21 + 16 - INT(LEN(t$) / 2), de = t$, bc = LEN(t$)
350 n = 6144 + 32 * (e% + h% + 1) + x%
360 REM Each line's VRAM address, low byte then high byte with
370 REM bit 6 set for writing. Port 191 takes the address, and
380 REM each byte to port 190 goes to the next character
390 FOR y% = 1 TO h%: g = 6144 + 32 * (e% + y% - 1) + x%: u%(y%) = g AND 255: v%(y%) = INT(g / 256) + 64: NEXT
400 REM A random field, about one cell in four alive, shown as it
410 REM is made
420 g% = 0: FOR y% = 1 TO h%: OUT 191, u%(y%): OUT 191, v%(y%): k% = y% * s%
430 FOR i% = k% + 1 TO k% + w%: c% = 0: IF RND(1) * 4 < 1 THEN c% = 1
440 a%(i%) = c%: OUT 190, c%: NEXT i%: NEXT y%
450 REM The next generation from a% into b%, shown as it is made.
460 REM l%, m% and r% are the sums of the columns left of, at and
470 REM right of the cell, three cells each, so t% counts the cell
480 REM and its eight neighbours. With t% = 3 the cell lives; with
490 REM t% = 4 it stays as it is
500 FOR y% = 1 TO h%: OUT 191, u%(y%): OUT 191, v%(y%): k% = y% * s%
510 l% = a%(k% - s%) + a%(k%) + a%(k% + s%): m% = a%(k% - p%) + a%(k% + 1) + a%(k% + q%)
520 FOR i% = k% + 1 TO k% + w%: r% = a%(i% - p%) + a%(i% + 1) + a%(i% + q%): t% = l% + m% + r%: l% = m%: m% = r%: c% = 0: IF t% = 3 THEN c% = 1 ELSE IF t% = 4 THEN c% = a%(i%)
530 b%(i%) = c%: OUT 190, c%: NEXT i%: NEXT y%
540 GOSUB 700: IF k$ = "Q" OR k$ = "q" THEN 800
550 IF k$ = "R" OR k$ = "r" THEN 420
560 REM The same from b% back into a%
570 FOR y% = 1 TO h%: OUT 191, u%(y%): OUT 191, v%(y%): k% = y% * s%
580 l% = b%(k% - s%) + b%(k%) + b%(k% + s%): m% = b%(k% - p%) + b%(k% + 1) + b%(k% + q%)
590 FOR i% = k% + 1 TO k% + w%: r% = b%(i% - p%) + b%(i% + 1) + b%(i% + q%): t% = l% + m% + r%: l% = m%: m% = r%: c% = 0: IF t% = 3 THEN c% = 1 ELSE IF t% = 4 THEN c% = b%(i%)
600 a%(i%) = c%: OUT 190, c%: NEXT i%: NEXT y%
610 GOSUB 700: IF k$ = "Q" OR k$ = "q" THEN 800
620 IF k$ = "R" OR k$ = "r" THEN 420
630 GOTO 500
700 REM Count the generation under the field and read a key
710 g% = g% + 1: t$ = "GENERATION" + STR$(g%): CALL vw, hl = n, de = t$, bc = LEN(t$)
720 k$ = INKEY$: RETURN
800 CALL vi, b = 0
810 PRINT g%; "GENERATIONS"
820 END
