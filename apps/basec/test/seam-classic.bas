10 REM Seam without ON CHANGE. See tools/res-seam.mjs
20 REM Arrow keys or W, A, S and D move. Space lights a
30 REM stick of dynamite. Q quits
40 REM The ROM services and the VDP console's entries, as in BOUNCE
50 DEF CALL vi = ROM 3: DEF CALL gl = ROM 17
60 DEF CALL vr = "VDP", 3, 8: DEF CALL vf = "VDP", 3, 9: DEF CALL vw = "VDP", 3, 10
70 DIM m%(703), e%(3), h%(3), d%(3)
80 REM Graphics I, 8x8 sprites: names 6144, colours 8192, sprites 6912
90 CALL vi, b = 1: FOR i% = 0 TO 7: READ v%: CALL vr, b = i%, a = v%: NEXT
100 DATA 0, 192, 6, 128, 0, 54, 7, 1
110 CALL vf, hl = 0, de = 16384, a = 0: CALL vf, hl = 6912, de = 1, a = 208
120 g$ = "12345678": FOR i% = 32 TO 95: CALL gl, b = i%, hl = g$
130 CALL vw, hl = 8 * i%, de = g$, bc = 8: NEXT
140 CALL vf, hl = 8196, de = 8, a = 241
150 REM Tiles, one to a colour: 128 dirt, 136 wall, 144 rock, 152 gem,
160 REM 160 air, 168 stick, 176 shut door, 184 open door, 192 heart,
170 REM 200 bar, 208 empty bar, 216 lit stick and 224 blast
180 FOR i% = 16 TO 28: READ v%: CALL vf, hl = 8192 + i%, de = 1, a = v%
190 h% = 64 * i%: GOSUB 260: NEXT
200 REM Sprites: the miner and a creature
210 FOR h% = 14336 TO 14344 STEP 8: GOSUB 260: NEXT
220 FOR i% = 0 TO 3: READ d%(i%): NEXT
230 DATA 97,34,0,136,0,68,0,17,0, 225,255,128,191,191,191,191,128,255
231 DATA 225,60,126,255,255,255,255,126,60, 113,0,24,60,126,255,126,60,24
232 DATA 81,24,60,24,60,60,60,60,60, 129,4,8,60,60,60,60,60,60
233 DATA 97,255,195,165,153,153,165,195,255, 33,255,129,129,129,135,129,129,255
234 DATA 129,0,102,255,255,255,126,60,24, 33,0,255,255,255,255,255,255,0
235 DATA 225,0,255,0,0,0,0,255,0, 177,18,8,60,60,60,60,60,60
236 DATA 177,145,82,60,239,60,82,145,0
237 DATA 60,126,24,126,189,60,36,102, 60,126,219,255,255,189,36,195
238 DATA 1, -1, 32, -32
240 hi% = 0: GOTO 300
250 REM Eight bytes of DATA to VRAM at h%
260 p$ = "": FOR j% = 1 TO 8: READ v%: p$ = p$ + CHR$(v%): NEXT
270 CALL vw, hl = h%, de = p$, bc = 8: RETURN
300 REM The title
310 CALL vf, hl = 6144, de = 768, a = 32
320 r% = 5: t$ = "S E A M": GOSUB 900
330 r% = 8: t$ = "DIG OUT THE GEMS TO OPEN": GOSUB 900
340 r% = 9: t$ = "THE DOOR. MIND YOUR AIR.": GOSUB 900
350 r% = 12: t$ = "ARROWS OR WASD MOVE": GOSUB 900
360 r% = 13: t$ = "SPACE LIGHTS DYNAMITE": GOSUB 900
370 r% = 14: t$ = "Q QUITS": GOSUB 900
380 r% = 18: t$ = "PRESS SPACE": GOSUB 900
390 IF KEY("Q") THEN 990
395 IF KEY(" ") = 0 THEN 390
400 RANDOM
410 t$ = "SCORE        HIGH        LEVEL  ": CALL vf, hl = 6144, de = 768, a = 32
420 CALL vw, hl = 6144, de = t$, bc = 32
430 t$ = "GEMS   /     STICKS": CALL vw, hl = 6185, de = t$, bc = 19
440 t$ = "AIR": CALL vw, hl = 6848, de = t$, bc = 3
450 GOSUB 1050: lw% = 0: GOSUB 1360
500 REM A new game
510 sc% = 0: lf% = 3: nx% = 500: lv% = 0: st% = 2
515 GOSUB 1000: GOSUB 1150: GOSUB 1250
520 REM The next level: rock, tunnels with creatures, then the rest
530 lv% = lv% + 1: gm% = 0: qt% = 4 + 2 * lv%: IF qt% > 20 THEN qt% = 20
535 ar% = 100: p% = 0: fz% = 0: m$ = "LEVEL" + STR$(lv%)
537 GOSUB 1100: GOSUB 1200: GOSUB 1300: GOSUB 1400: GOSUB 1450
540 FOR i% = 0 TO 3: e%(i%) = 0: h%(i%) = 0: GOSUB 940: NEXT
550 CALL vf, hl = 6208, de = 640, a = 136
560 FOR r% = 96 TO 640 STEP 32: CALL vf, hl = 6145 + r%, de = 30, a = 128
570 FOR k% = r% + 1 TO r% + 30: m%(k%) = 128: NEXT: m%(r%) = 136: m%(r% + 31) = 136: NEXT
580 FOR k% = 64 TO 95: m%(k%) = 136: m%(k% + 608) = 136: NEXT
590 t% = 144: n% = 30 + 12 * lv%: IF n% > 130 THEN n% = 130
595 GOSUB 960
600 k% = 97: t% = 32: GOSUB 920: k% = 638: t% = 128: GOSUB 920
605 k% = 669: GOSUB 920: k% = 670: t% = 176: GOSUB 920
610 n% = lv%: IF n% > 3 THEN n% = 3
620 FOR i% = 0 TO n%: k% = 32 * INT(8 + RND(1) * 12) + INT(4 + RND(1) * 20)
630 h%(i%) = k%: t% = 32: FOR k% = k% TO k% + 5: GOSUB 920: NEXT: NEXT
640 t% = 152: n% = qt% + 3: GOSUB 960: t% = 160: n% = 4: GOSUB 960
650 t% = 168: n% = 3: GOSUB 960
660 p% = 97: GOSUB 1450
670 FOR i% = 0 TO 3: e%(i%) = h%(i%): GOSUB 940: NEXT
680 REM The main loop. The miner moves on every second pass
690 GOSUB 980: k9% = (k9% + 1) AND 1023: IF KEY("Q") THEN 990
695 IF mt% > 0 THEN mt% = mt% - 1: IF mt% = 0 THEN m$ = "": GOSUB 1410
700 IF k9% AND 1 THEN 800
710 n% = p%: IF KEY(5) OR KEY("A") THEN n% = p% - 1: GOTO 750
720 IF KEY(6) OR KEY("D") THEN n% = p% + 1: GOTO 750
730 IF KEY(3) OR KEY("W") THEN n% = p% - 32: GOTO 750
740 IF KEY(4) OR KEY("S") THEN n% = p% + 32 ELSE 800
750 c% = m%(n%): IF c% = 32 THEN 795
755 ON (c% - 120) \ 8 GOTO 790, 800, 800, 760, 765, 775, 780, 1500
757 GOTO 800
760 gm% = gm% + 1: GOSUB 1200: sc% = sc% + 10 * lv%: GOSUB 1000: GOTO 792
765 ar% = ar% + 40: IF ar% > 100 THEN ar% = 100
770 GOSUB 1300: m$ = "FRESH AIR": GOSUB 1400: GOTO 792
775 st% = st% + 1: GOSUB 1250: m$ = "A STICK OF DYNAMITE": GOSUB 1400: GOTO 792
780 m$ = "THE DOOR NEEDS MORE GEMS": GOSUB 1400: GOTO 800
790 ar% = ar% - 1: GOSUB 1300
792 k% = n%: t% = 32: GOSUB 920
795 p% = n%: GOSUB 1450
797 FOR i% = 0 TO 3: IF e%(i%) = p% THEN dd% = 1
798 NEXT
800 IF (k9% AND 7) = 0 THEN ar% = ar% - 1: GOSUB 1300
805 IF ar% < 1 THEN dd% = 2
810 REM Dynamite, then one creature a pass
820 IF fz% = 0 THEN IF st% > 0 THEN IF KEY(" ") THEN GOSUB 1600
825 IF fz% > 0 THEN fz% = fz% - 1: IF fz% = 0 THEN GOSUB 1650
830 i% = k9% AND 3: k% = e%(i%): IF k% = 0 THEN 890
835 h% = k% + SGN((p% AND 31) - (k% AND 31)): v% = k% + 32 * SGN(p% \ 32 - k% \ 32)
840 IF RND(1) < 0.5 THEN n% = h%: h% = v% ELSE n% = v%
845 IF n% <> k% THEN IF m%(n%) = 32 THEN 870
850 n% = h%: IF n% <> k% THEN IF m%(n%) = 32 THEN 870
860 n% = k% + d%(INT(RND(1) * 4)): IF m%(n%) <> 32 THEN 890
870 e%(i%) = n%: GOSUB 940: IF n% = p% THEN dd% = 1
890 IF dd% = 0 THEN 690 ELSE 1700
900 REM Centre t$ on row r%
910 CALL vw, hl = 6160 + 32 * r% - LEN(t$) \ 2, de = t$, bc = LEN(t$): RETURN
920 REM Tile t% at k%, on the map and the screen
930 m%(k%) = t%: OUT 191, k% AND 255: OUT 191, 88 + k% \ 256: OUT 190, t%: RETURN
940 REM Creature i% where e%(i%) has it, or off the screen
945 y% = 200: k% = e%(i%): IF k% > 0 THEN y% = 8 * (k% \ 32) - 1
950 OUT 191, 4 + 4 * i%: OUT 191, 91: OUT 190, y%
955 OUT 190, 8 * (k% AND 31): OUT 190, 1: OUT 190, 13: RETURN
960 REM Bury n% of tile t% in the dirt
965 FOR j% = 1 TO n%
970 k% = 32 * INT(3 + RND(1) * 18) + INT(1 + RND(1) * 30): IF m%(k%) <> 128 THEN 970
975 GOSUB 930: NEXT: RETURN
980 REM Wait for the VDP's next frame, or a moment
982 w% = 0
984 w% = w% + 1: IF w% < 300 THEN IF INP(191) < 128 THEN 984
986 RETURN
990 CALL vi, b = 0: PRINT "YOUR BEST SCORE IS"; hi%: END
1000 REM The score, and a life for every 500
1010 t$ = RIGHT$("0000" + MID$(STR$(sc%), 2), 5): CALL vw, hl = 6150, de = t$, bc = 5
1020 IF sc% > hi% THEN hi% = sc%: GOSUB 1050
1030 IF sc% < nx% THEN RETURN
1035 nx% = nx% + 500: lf% = lf% + 1: GOSUB 1150: m$ = "AN EXTRA LIFE": GOSUB 1400
1040 RETURN
1050 REM The high score
1060 t$ = RIGHT$("0000" + MID$(STR$(hi%), 2), 5): CALL vw, hl = 6162, de = t$, bc = 5
1070 RETURN
1100 REM The level, which colours the dirt too
1110 t$ = RIGHT$(STR$(lv%), 2): CALL vw, hl = 6174, de = t$, bc = 2
1120 v% = 97: IF lv% MOD 3 = 2 THEN v% = 65 ELSE IF lv% MOD 3 = 0 THEN v% = 193
1130 CALL vf, hl = 8208, de = 1, a = v%: RETURN
1150 REM The lives, up to seven
1160 v% = lf%: IF v% > 7 THEN v% = 7
1170 CALL vf, hl = 6176, de = 8, a = 32: IF v% > 0 THEN CALL vf, hl = 6176, de = v%, a = 192
1180 RETURN
1200 REM The gems, and the door they open
1210 t$ = RIGHT$(STR$(gm%), 2) + "/" + RIGHT$(STR$(qt%), 2) + " "
1220 CALL vw, hl = 6190, de = t$, bc = LEN(t$): IF gm% <> qt% THEN RETURN
1230 k% = 670: t% = 184: GOSUB 920: m$ = "THE DOOR IS OPEN": GOTO 1400
1250 REM The sticks of dynamite
1260 t$ = STR$(st%) + " ": CALL vw, hl = 6204, de = t$, bc = LEN(t$): RETURN
1300 REM The air, four to a cell, and whether it is low
1310 v% = (ar% + 3) \ 4: CALL vf, hl = 6852, de = 26, a = 208
1320 IF v% > 0 THEN CALL vf, hl = 6852, de = v%, a = 200
1330 v% = ar% < 25: IF v% = lw% THEN RETURN
1340 lw% = v%: IF lw% THEN IF p% <> 670 THEN m$ = "YOUR AIR IS LOW": GOSUB 1400
1360 v% = 33: IF lw% THEN v% = 129
1370 CALL vf, hl = 8217, de = 1, a = v%: RETURN
1400 REM The message
1405 mt% = 40
1410 CALL vf, hl = 6880, de = 32, a = 32
1420 IF m$ <> "" THEN r% = 23: t$ = m$: GOSUB 900
1430 RETURN
1450 REM The miner, or off the screen at 0
1460 v% = 200: IF p% > 0 THEN v% = 8 * (p% \ 32) - 1
1470 OUT 191, 0: OUT 191, 91: OUT 190, v%
1480 OUT 190, 8 * (p% AND 31): OUT 190, 0: OUT 190, 15: RETURN
1500 REM Through the door: the air left is worth 2 a unit
1510 p% = n%: GOSUB 1450: m$ = "WELL DONE": GOSUB 1400
1520 IF ar% > 3 THEN ar% = ar% - 4: GOSUB 1300: sc% = sc% + 8: GOSUB 1000: GOTO 1520
1530 GOTO 520
1600 REM Light a stick
1610 st% = st% - 1: GOSUB 1250: fz% = 12: b% = p%: k% = b%: t% = 216: GOSUB 920: RETURN
1650 REM It goes off: rock and dirt go, and creatures by it
1655 m%(b%) = 32: FOR r% = b% - 32 TO b% + 32 STEP 32: FOR k% = r% - 1 TO r% + 1
1660 t% = m%(k%): IF t% = 32 OR t% = 128 OR t% = 144 THEN t% = 224: GOSUB 930
1665 IF k% = p% THEN dd% = 3
1670 FOR i% = 0 TO 3: IF e%(i%) <> k% THEN 1680
1675 e%(i%) = 0: v% = k%: GOSUB 940: k% = v%: sc% = sc% + 50 * lv%: GOSUB 1000
1680 NEXT: NEXT: NEXT
1685 FOR i% = 1 TO 6: GOSUB 980: NEXT
1690 t% = 32: FOR r% = b% - 32 TO b% + 32 STEP 32: FOR k% = r% - 1 TO r% + 1
1695 IF m%(k%) = 224 THEN GOSUB 930
1697 NEXT: NEXT: RETURN
1700 REM A life is lost
1710 IF dd% = 1 THEN m$ = "A CREATURE HAS YOU"
1720 IF dd% = 2 THEN m$ = "YOU ARE OUT OF AIR"
1730 IF dd% = 3 THEN m$ = "TOO CLOSE TO THE BLAST"
1740 dd% = 0: GOSUB 1400: lf% = lf% - 1: GOSUB 1150: ar% = 100: GOSUB 1300
1745 p% = 97: GOSUB 1450
1747 IF st% = 0 THEN st% = 1: GOSUB 1250
1750 FOR i% = 0 TO 3: IF e%(i%) > 0 THEN e%(i%) = h%(i%): GOSUB 940
1760 NEXT
1770 CALL vr, b = 7, a = 6: FOR i% = 1 TO 12: GOSUB 980: NEXT: CALL vr, b = 7, a = 1
1780 IF lf% > 0 THEN 690
1790 m$ = "GAME OVER. SPACE PLAYS AGAIN": GOSUB 1400
1800 IF KEY("Q") THEN 990
1810 IF KEY(" ") THEN 500 ELSE 1800
