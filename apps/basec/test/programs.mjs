// BASIC programs and what they print. BASE and BASEC must both give the same
// answer. A number is the code of the error reported in line 10.
export const programs=[
['SWAP of each kind',`
10 A=1.5:B=-2:SWAP A,B:PRINT A;B;
20 I%=300:J%=-7:SWAP I%,J%:PRINT I%;J%;
30 A$="LONG ONE":B$="":SWAP A$,B$:PRINT "(";A$;")(";B$;")";
40 SWAP A,A:PRINT A`,'-2 1.5 -7 300 ()(LONG ONE)-2'],
['SWAP of elements',`
10 DIM P(5),Q%(2,2),R$(3):I=1:P(1)=9:P(4)=8:Q%(1,2)=5:K%=6:R$(2)="R"+STR$(1):S$="S"
20 SWAP P(I),P(I*4):SWAP K%,Q%(I,LEN("AB")):SWAP S$,R$(I+1):SWAP P(0),X
30 PRINT P(1);P(4);K%;Q%(1,2);S$;R$(2);X`,'8 9 5 6 R 1S 0'],
['SWAP in a sort and in IF',`
10 DIM N$(5):FOR I=0 TO 5:READ N$(I):NEXT
20 F=0:FOR I=0 TO 4:IF N$(I)>N$(I+1) THEN SWAP N$(I),N$(I+1):F=1 ELSE G=G+1
30 NEXT:IF F THEN 20
40 FOR I=0 TO 5:PRINT N$(I);:NEXT:DATA E,B,F,A,D,C`,'ABCDEF'],
['SWAP of strings through collections',`
10 A$="A"+STR$(1):B$="B"+STR$(2):FOR I=1 TO 400:C$=STRING$(200,"X")+STR$(I):SWAP A$,B$:SWAP B$,D$(1):NEXT
20 PRINT A$;B$;D$(1);LEN(C$)`,/^(A 1|B 2|)(A 1|B 2|)(A 1|B 2|) ?204$/],
['SWAP seen by ON CHANGE and FOR',`
10 X=1:Y=2:ON CHANGE X,Y GOSUB 50:YIELD:SWAP X,Y:YIELD
20 L=5:FOR I=1 TO 6:PRINT I;:IF I=2 THEN SWAP I,L
30 NEXT:PRINT L:END
50 PRINT X;Y;:RETURN`,'1 2 2 1 1 2 6 2'],
['SWAP A,B$',"10 SWAP A,B$",13],['SWAP A,B%',"10 SWAP A,B%",13],['SWAP A',"10 SWAP A",2],['SWAP A,3',"10 SWAP A,3",2],
['Function names with keywords',`
10 DEF FNINT(X)=X+1:DEF FN TO(Y)=Y*2:DEF FNREM(X)=X+3:DEF FNDATA(X)=X+4:DEF FNKEY(X)=X+5
20 DEF fnor(X)=X+6:DEF FNYIELD(X)=INT(X/2):DEF FNP0S(X)=X
30 PRINT FNINT(1);FNTO(4);FN REM (2);FNDATA(2);FNKEY(2);1 OR FNOR(2);FNYIELD(9):REM FNTO(
40 READ A$:PRINT A$;"FNINT":DATA FNINT(1)`,'2 8 5 6 7 9 4 FNINT(1)FNINT'],
['Keywords later in a function name',`
10 DEF FNTOM(X)=X+1:DEF FNPRINT(X)=X*3:DEF FNSTR(X)=LEN(STR$(X)):PRINT FNTOM(3);FNPRINT(2);FNST(100);
20 DEF FNTON(X)=X+9:DEF FNAND(X)=X-1:DEF FNXORB(X)=X*X:PRINT FNTO(4);FNAND(9)AND 12;FNXORB(3)`,'4 6 4 13 8 9'],
['Default kinds and function names',`
10 DEFSTR A:DEFINT B:DEF FNA(X)=X+.5:DEF FNB(X)=X+.25:PRINT FNA(1);FNB(1)`,'1.5 1.25'],
...['%','$'].flatMap(k=>[['DEF FNA'+k,'10 DEF FNA'+k+'(X)=X',2],['FNA'+k+' in PRINT','10 PRINT FNA'+k+'(1)',2]]),
['A name defined again',`
10 DEF FNA(X)=1:PRINT FNA(1);:DEF FNA(X)=X*2:PRINT FNA(4);
20 FOR I=1 TO 2:ON I GOSUB 40,50:PRINT FNA(3);:NEXT:END
40 DEF FNA(X)=LEN(STRING$(X,"A")):RETURN
50 DEF FNA(X)=-X:RETURN`,'1 8 3 -3'],
['Strings made in a function',`
10 B$="QQ":DEF FNA(X)=LEN(STRING$(X,"A")+B$)
20 DEF FNB(X)=ASC(CHR$(X)+"A")+VAL(STR$(X))+(LEFT$("AB",1)=RIGHT$("CA",1))
30 DEF FNC(X)=VAL(MID$("123456",X,2))+LEN(HEX$(X*255))
40 PRINT FNA(3);FNB(65);FNC(2);FNA(FNC(1)-10)`,'5 129 26 6'],
['Strings of the caller live on',`
10 DEF FNL(X)=LEN(STRING$(200,"Z")+STR$(X)):DEF FNS(X)=X+1
20 FOR I=1 TO 60:T$="T"+STR$(I)
30 A$="("+STR$(I)+CHR$(64+FNL(I)-200)+STR$(FNS(FNL(I)))+")"+T$
40 IF A$<>"("+STR$(I)+CHR$(64+LEN(STR$(I)))+STR$(201+LEN(STR$(I)))+")T"+STR$(I) THEN PRINT "BAD";I;A$
50 NEXT:PRINT A$`,'( 60C 204)T 60'],
['Functions that call others, defined in either order',`
10 DEF FNA(X)=LEN(STRING$(100,"A")+STR$(FNB(X)))+X
20 DEF FNB(X)=LEN(STR$(X)+STRING$(120,"B")+STR$(FNC(X)))
30 DEF FNC(X)=LEN(LEFT$("CCCC"+STR$(X),4))
40 DEF FND(X)=LEN(STR$(X)+CHR$(FNA(X))+STR$(FNA(X)*1000)+STRING$(90,"D"))
50 FOR I=1 TO 40:S=S+FNA(I)+FNB(I)*FNC(I)+FND(I)+LEN(STR$(FNA(I))+STR$(FNB(I))):NEXT:PRINT S`,'29295'],
['Errors in a function that makes strings',`
10 ON ERROR GOTO 90:DEF FNA(X)=LEN(CHR$(X)+"A")/0:DEF FNB(X)=ASC(LEFT$("A",X)):X=7
20 PRINT FNA(65)
30 ON ERROR GOTO 90:PRINT LEN("A"+STR$(FNB(0)))
40 PRINT X;FNB(1):END
90 PRINT ERR;ERL;X;:RESUME 100
100 N=N+1:ON N GOTO 30,40`,'11 20 7 5 30 7 7 65'],
['A function in subscripts and conditions',`
10 DIM P(9),Q$(5):DEF FNA(X)=LEN(STR$(X)):P(FNA(5))=3:Q$(FNA(10)+1)="A"+STR$(FNA(1))
20 IF FNA(100)=4 AND Q$(4)="A"+STR$(FNA(1)) THEN PRINT P(2);Q$(FNA(10)+1);
30 FOR I=FNA(1) TO FNA(100):PRINT I;:NEXT:DIM Z(FNA(10)):Z(3)=1:PRINT MID$("ABCDEF",FNA(1),FNA(10));KEY(CHR$(64+FNA(1)))`,'3 A 2 2 3 4 BCD 0'],
['KEY of a string made in a function','10 DEF FNK(X)=KEY(CHR$(X)):PRINT FNK(65);LEN("A"+CHR$(66+FNK(65)))','0 2'],
['A deep chain of functions',`
10 DEF FNA(X)=LEN(STR$(X)):DEF FNB(X)=FNA(X)+LEN(STR$(FNA(X))):DEF FNC(X)=FNB(X)+LEN(STR$(FNB(X))):DEF FND(X)=FNC(X)+LEN(STR$(FNC(X)))
20 PRINT FND(1);LEN(STRING$(FND(2),65)+STR$(FND(3)))`,'8 10'],
['A function that calls itself',"10 DEF FNA(X)=LEN(STR$(FNA(X)))\n20 ON ERROR GOTO 40\n30 PRINT FNA(1)\n40 PRINT ERR;ERL",'7 30']
]
// Little free memory, so collections come at many places in the callers and
// the functions. The strings of both must live on.
for(const spare of [546])programs.push(['Collections with '+spare+' words free',`
5 DIM Z%(FRE(0)/2-${spare}):DIM K$(4):FOR I=0 TO 4:K$(I)="K"+STR$(I):NEXT
10 DEF FNA(X)=LEN("Q"+STR$(FNB(X)+X)+STRING$(80,"A")+STR$(FNB(X)))
20 DEF FNB(X)=ASC(RIGHT$(STRING$(90,"B")+CHR$(65+X),1))+LEN(K$(1)+STRING$(60,"C"))
30 DEF FNC(X)=VAL(MID$("9"+STR$(X)+STRING$(50,"D"),2,3))
40 FOR I=1 TO 25:A$="("+STR$(I)+K$(I-5*INT(I/5))+CHR$(FNB(I)-63)+STR$(FNC(I))+STR$(FNA(I))+K$(2)+STR$(FNC(I)+FNB(I))+")"
50 B$="("+STR$(I)+"K"+STR$(I-5*INT(I/5))+CHR$(65+I)+STR$(I)+STR$(89)+"K 2"+STR$(I+128+I)+")"
60 IF A$<>B$ THEN PRINT "BAD";I;A$;B$
70 NEXT:PRINT A$`,'( 25K 0Z 25 89K 2 178)'])
// An element's text that moves while a function runs, and numbers whose
// bytes would do harm if they were taken for a string.
for(const spare of [263])programs.push(['Text that moves, with '+spare+' words free',`
5 DIM Z%(FRE(0)/2-${spare}):DIM K$(4)
10 DEF FNA(X)=LEN(STRING$(70,"A")+STR$(INT(X))+STRING$(60,"B"))
20 DEF FNB(X)=FNA(X+.123457)*1.000001+LEN("Z"+STRING$(80,"C"))
40 FOR I=10 TO 60:G$=STRING$(40+I,"G"):K$(1)="K"+STR$(I):K$(2)="L"+STR$(I):G$=""
50 IF K$(1)+CHR$(64+FNA(I+.7654321)-132)+K$(2)+STR$(INT(FNB(I)))<>"K"+STR$(I)+"A"+"L"+STR$(I)+" 214" THEN PRINT "BAD";I
55 IF K$(2)<K$(1)+STR$(FNA(I)) THEN PRINT "LESS";I
60 IF LEN(K$(2)+STR$(FNA(I)+.123457)+RIGHT$(K$(1)+STR$(FNB(I)),2))<13 THEN PRINT "SHORT";I
70 NEXT:PRINT "E";K$(1)`,'EK 60'])
// Each function has temporaries of its own, five bytes each. These programs use
// more than 256 bytes of them.
const letter=i=>String.fromCharCode(65+i)
for(const count of [20]){
  const list=[...Array(count).keys()],defs=body=>list.map(i=>(10+i)+' DEF FN'+letter(i)+'(X)='+body(i)).join('\n')
  programs.push([count+' functions of numbers',defs(i=>`X*1.5+(X*2.5+(X*3.5+(X*4.5+X*${i})))`)+'\n100 A=1:B=2\n'+
    list.map(i=>`${110+i} PRINT A*2+(B*2+(A*B+FN${letter(i)}(2)));`).join('\n'),list.map(i=>32+2*i).join(' ')])
  programs.push([count+' functions of strings',defs(i=>`LEN("Q"+(STR$(X)+("A"+STR$(${i}))))`)+'\n100 A$="a"+STR$(1)\n'+
    list.map(i=>`${110+i} C$=(A$+"b")+("("+STR$(FN${letter(i)}(2))):IF LEFT$(C$,6)="a 1b( " THEN PRINT RIGHT$(C$,1);`).join('\n'),list.map(i=>i<10?6:7).join('')])
}
programs.push(
['First call and every kind of number',`
10 X=1:I%=5:ON CHANGE X,I% GOSUB 100
20 YIELD:PRINT "A":YIELD:PRINT "B"
30 X=2:YIELD:I%=-300:YIELD:X=1E10:YIELD
40 X=X:I%=I%:YIELD:PRINT "C":END
100 PRINT X;I%:RETURN`,'1 5 A B 2 5 2 -300 1E+10 -300 C'],
['One call for a list, with every kind of item',`
10 DIM P(12),Q%(3),R$(3):ON CHANGE X,A$,P(3),Q%(1),R$(2) GOSUB 100
20 YIELD:X=1:A$="A":P(3)=3:Q%(1)=4:R$(2)="R":YIELD
30 P(4)=9:R$(1)="N":YIELD:P(3)=4:YIELD:R$(2)="S":YIELD:END
100 N=N+1:PRINT N;X;A$;P(3);Q%(1);R$(2):RETURN`,'1 0 0 0 2 1 A 3 4 R 3 1 A 4 4 R 4 1 A 4 4 S'],
['Lists in order, and one value in two lists',`
10 ON CHANGE Y GOSUB 100:ON CHANGE X,Y GOSUB 200
20 YIELD:PRINT "-";:X=1:Y=1:YIELD:PRINT "-";:X=2:YIELD:END
100 PRINT "Y";:RETURN
200 PRINT "XY";:RETURN`,'YXY-YXY-XY'],
['A routine that changes another value, and its own until it settles',`
10 ON CHANGE X GOSUB 100:ON CHANGE Y GOSUB 200
20 X=5:YIELD:PRINT "DONE";X;Y:END
100 PRINT "X";X:IF X>2 THEN X=X-1
110 Y=X:RETURN
200 PRINT "Y";Y:RETURN`,'X 5 X 4 X 3 X 2 Y 2 DONE 2 2'],
['Writes by every statement',`
10 ON CHANGE X GOSUB 100:ON CHANGE A$ GOSUB 200:YIELD
20 READ X,A$:YIELD:DATA 7,DATA
30 FOR X=1 TO 2:YIELD:NEXT:YIELD
40 POKE VARPTR(A$),2:YIELD:END
100 PRINT "X";X;:RETURN
200 PRINT "A";A$;:RETURN`,'X 0 AX 7 ADATAX 1 X 2 X 3 ADA'],
['Text, not descriptors',`
10 A$="ABC":ON CHANGE A$ GOSUB 100:YIELD
20 A$="AB"+"C":YIELD:A$=LEFT$("ABCD",3):YIELD:PRINT "SAME"
30 A$="ABD":YIELD:A$="":YIELD:A$="":YIELD:A$="Z":YIELD:END
100 PRINT "(";A$;")":RETURN`,'(ABC) SAME (ABD) () (Z)'],
['Text across collections',`
10 DIM B$(20):A$="KEEP"+STR$(1):ON CHANGE A$ GOSUB 100:YIELD
20 FOR I=1 TO 300:B$(I AND 15)=STRING$(200,"X")+STR$(I):YIELD:NEXT
30 PRINT N:A$="KEEP"+STR$(1):YIELD:PRINT N:A$="KEEP"+STR$(2)
40 FOR I=1 TO 300:B$(I AND 15)=STRING$(200,"Y")+STR$(I):NEXT:YIELD:PRINT N:END
100 N=N+1:PRINT A$:RETURN`,'KEEP 1 1 1 KEEP 2 2'],
['A list in a loop and a statement run again',`
10 DIM P(9)
20 T=T+1:FOR I=0 TO 3:ON CHANGE P(I) GOSUB 100:NEXT:YIELD:IF T<3 THEN 20
30 I=9:P(9)=1:YIELD:P(0)=1:P(2)=1:YIELD:PRINT "END":END
100 PRINT "P";:RETURN`,'PPEND'],
['Leaving a routine by GOTO',`
10 ON CHANGE X GOSUB 100
20 YIELD:PRINT "A";
30 X=X+1:IF X<4 THEN YIELD
40 PRINT "E";X:END
100 IF X=0 THEN RETURN
110 GOTO 30`,'AE 4'],
['YIELD inside a routine',`
10 ON CHANGE X GOSUB 100:ON CHANGE Y GOSUB 200:YIELD:X=1:YIELD:PRINT "E":END
100 PRINT "(X";:Y=Y+1:YIELD:PRINT ")";:RETURN
200 PRINT "Y";:RETURN`,'(XY)(XY)E'],
['IF, ELSE and a colon after YIELD',`
10 ON CHANGE X GOSUB 100
20 IF X=0 THEN YIELD ELSE PRINT "NO"
30 IF X=1 THEN PRINT "NO" ELSE X=1:YIELD:PRINT "Z"
40 FOR I=1 TO 2:X=I*2:YIELD:NEXT:PRINT "E":END
100 PRINT "C";X;:RETURN`,'C 0 C 1 Z C 2 C 4 E'],
['The line after a call, and errors in a routine',`
10 ON ERROR GOTO 200:ON CHANGE X GOSUB 100
20 YIELD:PRINT 1/0
30 ON ERROR GOTO 200:X=5:YIELD:PRINT "E":END
100 IF X=5 THEN X=6:Z=1/0
110 RETURN
200 PRINT ERR;ERL;:IF ERL=20 THEN RESUME 30
210 RESUME 110`,'11 20 11 100 E'],
['Routines that never return fill the memory',`
10 ON ERROR GOTO 200:DIM B%(FRE(0)/2-200):ON CHANGE X GOSUB 100
20 YIELD
100 X=X+1:YIELD
200 PRINT ERR;ERL;X>10:END`,'7 100 -1'],
['Subscripts of an item are worked out once',`
10 DIM P(9),Q%(3,3),R$(4):I=1:C$="AB"
20 ON CHANGE P(I*2+1),Q%(I,LEN(C$)),R$(ASC(C$)-62) GOSUB 100:YIELD
30 I=3:P(3)=1:YIELD:Q%(1,2)=1:YIELD:R$(3)="X"+C$:YIELD:P(7)=1:Q%(3,2)=1:YIELD:PRINT "E":END
100 PRINT P(3);Q%(1,2);R$(3);",";:RETURN`,'0 0 , 1 0 , 1 1 , 1 1 XAB,E'],
['YIELD after a colon, THEN and ELSE',`
10 ON CHANGE X GOSUB 100
20 X=1:YIELD:PRINT "A";
30 IF X=1 THEN X=2:YIELD ELSE PRINT "NO"
40 IF X=1 THEN PRINT "NO" ELSE YIELD
50 X=3
60 YIELD
70 IF X=3 THEN YIELD
80 GOSUB 200:YIELD:PRINT "E":END
100 PRINT "C";X;:RETURN
200 X=4:RETURN`,'C 1 AC 2 C 3 C 4 E'],
['The names KEY, KEY$ and KEYS','10 KEY=2:KEY$="K":KEYS=3:PRINT KEY;KEY$','3 K']
)
// Text left after a statement, and statements that cannot start as written.
for(const [row,code] of [['GOSUB 100 X',2],['GOSUB 100,200',2],['A=1 2 B',2],['A=1)',2],['DIM A(1),B',2],['PRINT 1 GOTO 100',2],['(A)=1',2],['IF 1 THEN A',2],
  ['DEF FNA(X)=X+1 JUNK:PRINT FNA(1)',2],['DEF FNA(X)="A" J:PRINT FNA(1)',13],['A$=1',13],['RUN',0],['A=USR(1)',0],
  ['ON CHANGE X GOTO 10',2],['ON CHANGE 3 GOSUB 10',2],['YIELD 5',2],['PRINT KEY("*")',5],['ON CHANGE P(11) GOSUB 10',9]])
  programs.push([row,'10 '+row+'\n100 RETURN\n200 RETURN',code])
// Every run-time error, trapped, then one that is not.
for(const [code,row,more=''] of [[1,'NEXT'],[3,'RETURN'],[4,'READ A'],[5,'A=SQR(-1)'],[6,'A=1E38*1E9'],[7,'DIM A(16000)'],[9,'DIM A(3):A(4)=1'],[10,'DIM A(3):DIM A(3)'],
  [11,'A=1/0'],[15,'A$=STRING$(200,"A"):A$=A$+A$'],[52,'PRINT#3,1'],[5,'A=ASC("")'],[11,'DEF FNB(X)=X/0:A=FNB(2)'],[5,'A=(-2)^0.5'],[5,'A$=CHR$(256)']])
  programs.push(['Trapped: '+row,'10 ON ERROR GOTO 40\n20 '+row+'\n30 PRINT "MISSED":END\n40 PRINT ERR;ERL'+more,code+' 20'])
programs.push(['An error that nothing traps','10 PRINT "GO":A=1/0',/GO\s*\??DIVISION BY ZERO ERROR IN 10/])
// Numbers. The answers are worked out here, to the seven digits BASIC shows.
const near=(name,row,values)=>programs.push([name,'10 '+row,values])
near('Whole numbers and order of work','PRINT 7-2*3;(7-2)*3;-2^2;2^10;17/4;INT(-3.5);SGN(-4);ABS(-9);7 AND 3;4 OR 1;NOT 0;5>3;5=3','1 15 -4 1024 4.25 -4 -1 9 3 5 -1 -1 0')
near('Functions of numbers','PRINT SQR(2);EXP(1);LOG(10);SIN(1);COS(1);TAN(1);ATN(1)',
  [Math.sqrt(2),Math.E,Math.log(10),Math.sin(1),Math.cos(1),Math.tan(1),Math.atan(1)])
near('Large and small numbers','PRINT 1E10;1.5E-10;123456*1000;1/3;2^0.5;10^-3',[1e10,1.5e-10,123456000,1/3,Math.SQRT2,1e-3])
near('Text','PRINT LEFT$("HELLO",2);RIGHT$("HELLO",3);MID$("HELLO",2,3);CHR$(65);ASC("A");LEN("ABC");VAL("12.5");HEX$(255);"A"<"B"','HELLOELLA 65 3 12.5 FF-1')
programs.push(['Loops, DATA and RESTORE',`
10 FOR I=1 TO 3:FOR J=3 TO 1 STEP -1:S=S+I*J:NEXT J:NEXT I:PRINT S;
20 READ A,B$,C%:PRINT A;B$;C%;:RESTORE:READ D:PRINT D;
30 FOR I%=5 TO 1:PRINT "ONCE";:NEXT:ON 2 GOTO 40,50
40 PRINT "NO"
50 PRINT "E":DATA 1.5,"X,Y",-7`,/^36 1\.5 X,Y-7 1\.5 (ONCE ?)?E$/])
// Files. SCORE.DAT holds OLD before each, and the fourth item after it.
const W='OPEN 1,"SCORE.DAT","W"',R='OPEN 1,"SCORE.DAT","R"'
const rows=list=>list.map((l,i)=>(i+1)*10+' '+l).join('\n')
export const files=[
  ['Eighty records',rows([W,'FOR I%=1 TO 80:PRINT#1,I%:NEXT:CLOSE 1',R+':FOR I%=1 TO 80:INPUT#1,K%:S%=S%+K%:NEXT:CLOSE 1:PRINT S%']),'3240',Array.from({length:80},(_,i)=>` ${i+1} \r\n`).join('')],
  ['Fields',rows([W+':PRINT#1,"ALPHA,12.5":CLOSE 1',R+':INPUT#1,A$,X:PRINT A$;X']),'ALPHA 12.5','ALPHA,12.5\r\n'],
  ['A file closed by the end of the program',rows([W+':PRINT#1,"DONE":PRINT "OK"']),'OK','DONE\r\n'],
  ['An error leaves the old file',rows([W+':PRINT#1,"PART"','PRINT 1/0']),/DIVISION BY ZERO ERROR IN 20/,'OLD'],
  ['Reading a file open for writing',rows([W+':PRINT#1,"PART"','INPUT#1,A$']),/FILE I\/O ERROR IN 20/,'OLD'],
  ['An error while a file is open, trapped',rows([W+':ON ERROR GOTO 30','OPEN 1,"TTY:"','PRINT ERR;ERL:PRINT#1,19:CLOSE 1:'+R+':INPUT#1,N%:PRINT N%']),'52 20 19',' 19 \r\n']
]
// What is typed at a running program. ^C holds Ctrl-C on the matrix keyboard.
export const typed=[
  ['A line and a number','10 INPUT A$,B:PRINT "<";A$;">";B','HI,5\r','? HI,5 <HI> 5'],
  ['A bad number','10 INPUT A:PRINT A','X\r7\r','? X ?REDO FROM START ? 7 7'],
  ['Backspace','10 INPUT A$:PRINT "<";A$;">";LEN(A$)','\bAX\b\bBC\r',/<BC> 2$/],
  ['A full line','10 INPUT A$:PRINT LEN(A$)','Y'.repeat(80)+'\r',/Y{80} 80$/],
  ['GET','10 GET A$:IF A$="" THEN 10\n20 PRINT "GOT";ASC(A$)','q','GOT 113'],
  ['Ctrl-C in a loop','10 X=X+1\n20 GOTO 10','^C',/^Break in [12]0$/],
  ['Ctrl-C in FOR on one line','10 FOR J=1 TO 1E9:FOR I%=1 TO 30000:NEXT:NEXT','^C','Break in 10'],
  ['Ctrl-C at INPUT','10 X=1\n20 INPUT "NAME";A$:PRINT "NO"','AB^C','NAME? AB Break in 20'],
  ['Ctrl-C past ON ERROR','10 ON ERROR GOTO 40\n20 X=X+1\n30 GOTO 20\n40 PRINT "TRAPPED"','^C',/^Break in [23]0$/],
  ['Ctrl-C in a list that never settles','10 ON CHANGE X GOSUB 100\n20 YIELD:END\n100 X=X+1:RETURN','^C',/^Break in (20|100)$/]
]
