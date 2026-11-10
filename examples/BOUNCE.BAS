10 rem Bounce: sprites on the PICO9918 from Baza BASIC
20 rem Tap A left, D right, W up or S down. Q quits
30 rem The ROM services: VIDEO claims the screen,
40 rem TONE beeps and the font gives its address
50 def call vi=rom 3:def call bp=rom 4:def call ft=rom 15
60 rem The PICO console's VDP entries: register,
70 rem fill VRAM and copy RAM to VRAM
80 def call vr="PICO",3,8:def call vf="PICO",3,9
90 def call vw="PICO",3,10
100 call vi,b=1
110 rem Graphics I with 16x16 sprites: names at 1800h,
120 rem colours 2000h, sprites 1B00h, their patterns 3800h
130 for i=0 to 7:read v:call vr,b=i,a=v:next
140 data 0,194,6,128,0,54,7,1
150 call vf,hl=0,de=16384,a=0
160 rem The ROM's font for characters 32 to 127
170 call ft:f=reg("HL"):call vw,hl=256,de=f,bc=768
180 rem Two stars, characters 1 and 2, and a brick, 8
190 p$="":for i=1 to 16:read v:p$=p$+chr$(v):next
200 call vw,hl=8,de=p$,bc=16
210 data 0,0,0,16,0,0,0,0,16,16,124,56,108,68,0,0
220 p$="":for i=1 to 8:read v:p$=p$+chr$(v):next
230 call vw,hl=64,de=p$,bc=8
240 data 255,128,128,128,255,8,8,8
250 rem Colours: text yellow, stars white, bricks red
260 call vf,hl=8192,de=32,a=177
270 call vf,hl=8192,de=1,a=241:call vf,hl=8193,de=1,a=134
280 rem The playfield: a brick wall and random stars
290 call vf,hl=6144,de=768,a=32
300 call vf,hl=6144,de=32,a=8:call vf,hl=6880,de=32,a=8
310 for i=1 to 22:l=6144+32*i
320 call vf,hl=l,de=1,a=8:call vf,hl=l+31,de=1,a=8:next
330 for i=1 to 40:r=2+int(rnd(1)*20):c=1+int(rnd(1)*30)
340 call vf,hl=6144+32*r+c,de=1,a=1+int(rnd(1)*2):next
350 t$=" BAZA BASIC ON THE PICO9918 "
360 call vw,hl=6146,de=t$,bc=len(t$)
370 rem Sprite patterns: a ball and a ship
380 s$="":for i=1 to 64:read v:s$=s$+chr$(v):next
390 call vw,hl=14336,de=s$,bc=64
400 data 7,31,63,127,127,255,255,255,255,255,255,127,127,63,31,7
410 data 224,248,252,254,254,255,255,255,255,255,255,254,254,252,248,224
420 data 1,3,3,7,7,15,31,63,127,255,255,249,240,224,192,128
430 data 128,192,192,224,224,240,248,252,254,255,255,159,15,7,3,1
440 rem Four balls, sprites 0 to 3, and the ship, 4
450 dim x(3),y(3),dx(3),dy(3)
460 for i=0 to 3:x(i)=20+i*48:y(i)=20+i*30
470 dx(i)=1+i:dy(i)=4-i:read c:ad=6912+4*i
480 call vf,hl=ad+2,de=1,a=0:call vf,hl=ad+3,de=1,a=c:next
490 data 8,3,7,13
500 px=120:py=150
510 call vf,hl=6930,de=1,a=4:call vf,hl=6931,de=1,a=15
520 call vf,hl=6932,de=1,a=208
530 sc=0:gosub 800
540 rem The main loop, one frame a pass
550 gosub 900
560 for i=0 to 3
570 x(i)=x(i)+dx(i)
580 if x(i)<8 or x(i)>232 then dx(i)=-dx(i):x(i)=x(i)+2*dx(i):call bp,b=40,de=30
590 y(i)=y(i)+dy(i)
600 if y(i)<8 or y(i)>168 then dy(i)=-dy(i):y(i)=y(i)+2*dy(i):call bp,b=50,de=30
605 rem A ball falling onto the ship is caught
610 if dy(i)>0 and abs(x(i)-px)<14 and abs(y(i)-py)<14 then dy(i)=-dy(i):sc=sc+1:gosub 800:call bp,b=20,de=80
620 ad=6912+4*i:call vf,hl=ad,de=1,a=y(i):call vf,hl=ad+1,de=1,a=x(i)
630 next
640 k$=inkey$:if k$="Q" or k$="q" then 700
650 if (k$="A" or k$="a") and px>12 then px=px-6
660 if (k$="D" or k$="d") and px<228 then px=px+6
670 if (k$="W" or k$="w") and py>12 then py=py-6
680 if (k$="S" or k$="s") and py<164 then py=py+6
690 call vf,hl=6928,de=1,a=py:call vf,hl=6929,de=1,a=px:goto 550
700 call vi,b=0
710 print "THANKS FOR PLAYING. SCORE";sc
720 end
800 rem The score, on the bottom wall
810 t$=" SCORE"+str$(sc)+" ":call vw,hl=6882,de=t$,bc=len(t$):return
900 rem Wait for the VDP's next frame, or a moment
910 w=0
920 w=w+1:if inp(191)<128 and w<300 then 920
930 return
