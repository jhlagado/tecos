10 REM Life on the PICO9918: R new field, Q quit
20 DEF CALL vi = ROM 3: DEF CALL gl = ROM 17
30 DEF CALL vr = "PICO", 3, 8: DEF CALL vf = "PICO", 3, 9: DEF CALL vw = "PICO", 3, 10
40 w% = 32: h% = 24: s% = w% + 2: z% = s% + s%: p% = s% - 1: q% = s% + 1: o% = z% + 1
50 wt% = w% / 2: ht% = h% / 2: nn% = s% * (h% + 2)
60 DIM a%(nn% + nn%), u%(ht%), v%(ht% + ht%)
70 CALL vi, b = 1: FOR i% = 0 TO 7: READ v%: CALL vr, b = i%, a = v%: NEXT
80 DATA 0, 192, 6, 128, 0, 54, 7, 1
90 CALL vf, hl = 0, de = 16384, a = 0: CALL vf, hl = 6912, de = 1, a = 208
100 g$ = "12345678": FOR c% = 32 TO 90: CALL gl, b = c%, hl = g$: CALL vw, hl = 256 + 8 * (c% - 32), de = g$, bc = 8: NEXT
110 c$ = "": FOR c% = 0 TO 15: t% = (c% AND 1) * 224 + (c% AND 2) * 7: d% = (c% AND 4) * 56 + (c% AND 8) * 7 / 4
120 c$ = c$ + CHR$(t%) + CHR$(t%) + CHR$(t%) + CHR$(0) + CHR$(d%) + CHR$(d%) + CHR$(d%) + CHR$(0): NEXT
130 CALL vw, hl = 0, de = c$, bc = 128: CALL vf, hl = 128, de = 8, a = 255
140 CALL vf, hl = 8192, de = 32, a = 241: CALL vf, hl = 8192, de = 2, a = 177: CALL vf, hl = 8194, de = 1, a = 68
150 x% = INT((32 - wt%) / 2): e% = INT((24 - ht%) / 2)
160 FOR sb = 6144 TO 7168 STEP 1024: CALL vf, hl = sb, de = 768, a = 32
170 FOR y% = e% - 1 TO e% + ht%: CALL vf, hl = sb + 32 * y% + x% - 1, de = wt% + 2, a = 16: NEXT y%
180 t$ = "CONWAY'S LIFE": CALL vw, hl = sb + 64 + 16 - INT(LEN(t$) / 2), de = t$, bc = LEN(t$)
190 t$ = "R NEW FIELD   Q QUIT": CALL vw, hl = sb + 672 + 16 - INT(LEN(t$) / 2), de = t$, bc = LEN(t$): NEXT sb
200 FOR y% = 1 TO ht%: g = 6144 + 32 * (e% + y% - 1) + x%: u%(y%) = g AND 255: v%(y%) = INT(g / 256) + 64: v%(y% + ht%) = v%(y%) + 4: NEXT
210 cn% = 6144 + 32 * (e% + ht% + 1) + x%
220 CALL vr, b = 2, a = 6: g% = 0: f% = 0: FOR y% = 1 TO ht%: OUT 191, u%(y%): OUT 191, v%(y%): k% = (y% + y% - 1) * s%
230 FOR j% = k% + 2 TO k% + w% STEP 2: r% = RND(1) * 256: c% = r% \ 16: c% = c% AND r%: a%(j% - 1) = c% AND 1: d% = c% \ 2: a%(j%) = d% AND 1
240 d% = d% \ 2: a%(j% + p%) = d% AND 1: a%(j% + s%) = c% \ 8: OUT 190, c%: NEXT j%: NEXT y%
250 nf% = nn% - f%: dd% = nf% - f%: w1% = dd% - 1: w3% = p% + dd%: w4% = s% + dd%: k% = f% - s%: sh% = ht%: cg% = cn% + 1024: fr% = 7: IF nf% = 0 THEN sh% = 0: cg% = cn%: fr% = 6
260 FOR y% = 1 TO ht%: OUT 191, u%(y%): OUT 191, v%(y% + sh%): k% = k% + z%
270 d% = a%(k% + 1) + a%(k% + q%): ma% = d% + a%(k% - p%): mb% = d% + a%(k% + o%): la% = 0: lb% = 0
280 FOR j% = k% + 2 TO k% + w% STEP 2: d% = a%(j%) + a%(j% + s%): xa% = d% + a%(j% - s%): xb% = d% + a%(j% + z%)
290 d% = a%(j% + 1) + a%(j% + q%): ra% = d% + a%(j% - p%): rb% = d% + a%(j% + o%)
300 t% = mb% + xb% + rb%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j% + s%)
310 a%(j% + w4%) = n%: c% = n%: t% = lb% + mb% + xb%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j% + p%)
320 a%(j% + w3%) = n%: c% = c% + c% + n%: t% = ma% + xa% + ra%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j%)
330 a%(j% + dd%) = n%: c% = c% + c% + n%: t% = la% + ma% + xa%: n% = 0: IF t% = 3 THEN n% = 1 ELSE IF t% = 4 THEN n% = a%(j% - 1)
340 a%(j% + w1%) = n%: c% = c% + c% + n%: OUT 190, c%: la% = xa%: ma% = ra%: lb% = xb%: mb% = rb%: NEXT j%: NEXT y%
350 f% = nf%: g% = g% + 1: t$ = "GENERATION" + STR$(g%): CALL vw, hl = cg%, de = t$, bc = LEN(t$): CALL vr, b = 2, a = fr%
360 k$ = INKEY$: IF k$ = "Q" OR k$ = "q" THEN 390
370 IF k$ = "R" OR k$ = "r" THEN 220
380 GOTO 250
390 CALL vi, b = 0: PRINT g%; "GENERATIONS": END
