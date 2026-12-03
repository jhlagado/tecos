10 REM Life: Conway's Game of Life on the TMS9918 from BAZ BASIC
20 REM A torus of 80 x 48 cells on the 40 x 24 text screen, each
30 REM character showing a block of 2 x 2 cells. R starts again
40 REM from a new random field, Q quits
50 REM The video service claims the screen from the console
60 DEF CALL vi = ROM 3
70 w% = 80: h% = 48
80 REM The field with a border cell all round, so that every
90 REM cell has eight neighbours; the next generation goes in b%
100 DIM a%(81, 49), b%(81, 49)
110 CALL vi, b = 1
120 REM Text mode, the screen on and yellow on black: names at
130 REM &H0800, patterns at &H0000. Port 191 takes a register's
140 REM value, then 128 plus its number
150 FOR i% = 0 TO 7: READ v%: OUT 191, v%: OUT 191, 128 + i%: NEXT
160 DATA 0, 208, 2, 0, 0, 0, 0, 177
170 REM Characters 0 to 15, one for each pattern of four cells.
180 REM Bits 8 and 4 are the top pair, 2 and 1 the bottom pair.
190 REM A character is 6 x 8 dots, so a cell is 3 x 4 dots: 2 x 3
200 REM of them lit, leaving a gap between cells
210 OUT 191, 0: OUT 191, 64
220 FOR p% = 0 TO 15
230 t% = 0: IF p% AND 8 THEN t% = 192
240 IF p% AND 4 THEN t% = t% + 24
250 u% = 0: IF p% AND 2 THEN u% = 192
260 IF p% AND 1 THEN u% = u% + 24
270 OUT 190, t%: OUT 190, t%: OUT 190, t%: OUT 190, 0
280 OUT 190, u%: OUT 190, u%: OUT 190, u%: OUT 190, 0
290 NEXT
300 REM A random field, about one cell in four alive
310 g% = 0
320 FOR y% = 1 TO h%: FOR x% = 1 TO w%
330 b%(x%, y%) = 0: IF RND(1) < .25 THEN b%(x%, y%) = 1
340 NEXT x%: NEXT y%
350 GOTO 600
400 REM Wrap the edges: rows 0 and 49 copy rows 48 and 1, then
410 REM columns 0 and 81 copy columns 80 and 1, corners too
420 FOR x% = 1 TO w%: a%(x%, 0) = a%(x%, h%): a%(x%, h% + 1) = a%(x%, 1): NEXT
430 FOR y% = 0 TO h% + 1: a%(0, y%) = a%(w%, y%): a%(w% + 1, y%) = a%(1, y%): NEXT
440 REM The next generation. l%, m% and r% are the sums of the
450 REM columns left of, at and right of x%, three cells each, so
460 REM t% counts the cell and its eight neighbours. With t% = 3
470 REM the cell lives; with t% = 4 it stays as it is
480 FOR y% = 1 TO h%
490 l% = a%(0, y% - 1) + a%(0, y%) + a%(0, y% + 1)
500 n% = a%(1, y%): m% = a%(1, y% - 1) + n% + a%(1, y% + 1)
510 FOR x% = 1 TO w%
520 c% = n%: n% = a%(x% + 1, y%)
530 r% = a%(x% + 1, y% - 1) + n% + a%(x% + 1, y% + 1)
540 t% = l% + m% + r%
550 IF t% = 3 THEN b%(x%, y%) = 1 ELSE IF t% = 4 THEN b%(x%, y%) = c% ELSE b%(x%, y%) = 0
560 l% = m%: m% = r%
570 NEXT x%: NEXT y%
600 REM Show the generation, one character for each 2 x 2 block,
610 REM and copy it back to a%. The name table starts at &H0800,
620 REM and each write to port 190 moves on to the next character
630 OUT 191, 0: OUT 191, 72
640 FOR y% = 1 TO h% STEP 2: FOR x% = 1 TO w% STEP 2
650 tl% = b%(x%, y%): tr% = b%(x% + 1, y%)
660 bl% = b%(x%, y% + 1): br% = b%(x% + 1, y% + 1)
670 OUT 190, tl% * 8 + tr% * 4 + bl% * 2 + br%
680 a%(x%, y%) = tl%: a%(x% + 1, y%) = tr%
690 a%(x%, y% + 1) = bl%: a%(x% + 1, y% + 1) = br%
700 NEXT x%: NEXT y%
710 g% = g% + 1
720 k$ = INKEY$: IF k$ = "Q" OR k$ = "q" THEN 800
730 IF k$ = "R" OR k$ = "r" THEN 300
740 GOTO 400
800 CALL vi, b = 0
810 PRINT g%; "GENERATIONS"
820 END
