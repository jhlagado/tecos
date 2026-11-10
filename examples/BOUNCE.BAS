10 rem bounce: sprites on the pico9918 from baza basic
20 rem tap a left, d right, w up or s down. q quits
30 rem the rom services: video claims the screen,
40 rem tone beeps and the font gives its address
50 def call vi = rom 3: def call bp = rom 4: def call ft = rom 15
60 rem the pico console's vdp entries: register,
70 rem fill vram and copy ram to vram
80 def call vr = "PICO", 3, 8: def call vf = "PICO", 3, 9
90 def call vw = "PICO", 3, 10
100 call vi, b = 1
110 rem graphics i with 16x16 sprites: names at 1800h,
120 rem colours 2000h, sprites 1b00h, their patterns 3800h
130 for i = 0 to 7: read v: call vr, b = i, a = v: next
140 data 0, 194, 6, 128, 0, 54, 7, 1
150 call vf, hl = 0, de = 16384, a = 0
160 rem the rom's font for characters 32 to 127
170 call ft: f = reg("HL"): call vw, hl = 256, de = f, bc = 768
180 rem two stars, characters 1 and 2, and a brick, 8
190 p$ = "": for i = 1 to 16: read v: p$ = p$ + chr$(v): next
200 call vw, hl = 8, de = p$, bc = 16
210 data 0, 0, 0, 16, 0, 0, 0, 0, 16, 16, 124, 56, 108, 68, 0, 0
220 p$ = "": for i = 1 to 8: read v: p$ = p$ + chr$(v): next
230 call vw, hl = 64, de = p$, bc = 8
240 data 255, 128, 128, 128, 255, 8, 8, 8
250 rem colours: text yellow, stars white, bricks red
260 call vf, hl = 8192, de = 32, a = 177
270 call vf, hl = 8192, de = 1, a = 241: call vf, hl = 8193, de = 1, a = 134
280 rem the playfield: a brick wall and random stars
290 call vf, hl = 6144, de = 768, a = 32
300 call vf, hl = 6144, de = 32, a = 8: call vf, hl = 6880, de = 32, a = 8
310 for i = 1 to 22: l = 6144 + 32 * i
320 call vf, hl = l, de = 1, a = 8: call vf, hl = l + 31, de = 1, a = 8: next
330 for i = 1 to 40: r = 2 + int(rnd(1) * 20): c = 1 + int(rnd(1) * 30)
340 call vf, hl = 6144 + 32 * r + c, de = 1, a = 1 + int(rnd(1) * 2): next
350 t$ = " BAZA BASIC ON THE PICO9918 "
360 call vw, hl = 6146, de = t$, bc = len(t$)
370 rem sprite patterns: a ball and a ship
380 s$ = "": for i = 1 to 64: read v: s$ = s$ + chr$(v): next
390 call vw, hl = 14336, de = s$, bc = 64
400 data 7, 31, 63, 127, 127, 255, 255, 255, 255, 255, 255, 127, 127, 63, 31, 7
410 data 224, 248, 252, 254, 254, 255, 255, 255
415 data 255, 255, 255, 254, 254, 252, 248, 224
420 data 1, 3, 3, 7, 7, 15, 31, 63, 127, 255, 255, 249, 240, 224, 192, 128
430 data 128, 192, 192, 224, 224, 240, 248, 252
435 data 254, 255, 255, 159, 15, 7, 3, 1
440 rem four balls, sprites 0 to 3, and the ship, 4. the loop's
445 rem numbers are integers, which baza compiles as 16-bit code
450 dim x%(3), y%(3), dx%(3), dy%(3), a%(3)
460 for i = 0 to 3: x%(i) = 20 + i * 48: y%(i) = 20 + i * 30
470 dx%(i) = 1 + i: dy%(i) = 4 - i: read c: ad = 6912 + 4 * i: a%(i) = ad
480 call vf, hl = ad + 2, de = 1, a = 0: call vf, hl = ad + 3, de = 1, a = c
485 next
490 data 8, 3, 7, 13
500 px% = 120: py% = 150
510 call vf, hl = 6930, de = 1, a = 4: call vf, hl = 6931, de = 1, a = 15
520 call vf, hl = 6932, de = 1, a = 208
530 sc% = 0: gosub 800
535 call vf, hl = 6928, de = 1, a = py%: call vf, hl = 6929, de = 1, a = px%
540 rem the main loop, one frame a pass
550 gosub 900
560 for i% = 0 to 3
570 x%(i%) = x%(i%) + dx%(i%)
572 if x%(i%) < 8 then 580
574 if x%(i%) <= 232 then 590
580 dx%(i%) = 0 - dx%(i%): x%(i%) = x%(i%) + dx%(i%)
585 x%(i%) = x%(i%) + dx%(i%): call bp, b = 40, de = 30
590 y%(i%) = y%(i%) + dy%(i%)
592 if y%(i%) < 8 then 600
594 if y%(i%) <= 168 then 605
600 dy%(i%) = 0 - dy%(i%): y%(i%) = y%(i%) + dy%(i%)
602 y%(i%) = y%(i%) + dy%(i%): call bp, b = 50, de = 30
605 rem a ball falling onto the ship is caught
606 if dy%(i%) <= 0 then 620
608 d% = x%(i%) - px%: if d% < 0 then d% = 0 - d%
610 if d% >= 14 then 620
612 d% = y%(i%) - py%: if d% < 0 then d% = 0 - d%
614 if d% >= 14 then 620
616 dy%(i%) = 0 - dy%(i%): sc% = sc% + 1: gosub 800: call bp, b = 20, de = 80
620 ad% = a%(i%): call vf, hl = ad%, de = 1, a = y%(i%)
625 ad% = ad% + 1: call vf, hl = ad%, de = 1, a = x%(i%)
630 next
640 k$ = inkey$: if k$ = "" then 695
645 if k$ = "Q" or k$ = "q" then 700
650 if (k$ = "A" or k$ = "a") and px% > 12 then px% = px% - 6
660 if (k$ = "D" or k$ = "d") and px% < 228 then px% = px% + 6
670 if (k$ = "W" or k$ = "w") and py% > 12 then py% = py% - 6
680 if (k$ = "S" or k$ = "s") and py% < 164 then py% = py% + 6
690 call vf, hl = 6928, de = 1, a = py%: call vf, hl = 6929, de = 1, a = px%
695 goto 550
700 call vi, b = 0
710 print "THANKS FOR PLAYING. SCORE"; sc%
720 end
800 rem the score, on the bottom wall
810 t$ = " SCORE" + str$(sc%) + " ": call vw, hl = 6882, de = t$, bc = len(t$)
820 return
900 rem wait for the vdp's next frame, or a moment
910 w% = 0
920 w% = w% + 1: if w% >= 300 then 930
925 if inp(191) < 128 then 920
930 return
