// SWAP and DEF FN in build/packed.com, or compiled by build/BASEC.COM. Both
// must give the same results.
// node tools/res-parity.mjs TECOS [SHARE/SHARES] [compiled]
import assert from 'node:assert/strict'
import {run} from './res-watch.mjs'
const [share,shares]=(process.argv[3]??'0/1').split('/').map(Number),failed=[]
const cases=[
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
for(const spare of [520,533,546,559,572,585,598,611])cases.push(['Collections with '+spare+' words free',`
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
for(const spare of [250,263,276,289,302,315])cases.push(['Text that moves, with '+spare+' words free',`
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
for(const count of [8,12,20]){
  const list=[...Array(count).keys()],defs=body=>list.map(i=>(10+i)+' DEF FN'+letter(i)+'(X)='+body(i)).join('\n')
  cases.push([count+' functions of numbers',defs(i=>`X*1.5+(X*2.5+(X*3.5+(X*4.5+X*${i})))`)+'\n100 A=1:B=2\n'+
    list.map(i=>`${110+i} PRINT A*2+(B*2+(A*B+FN${letter(i)}(2)));`).join('\n'),list.map(i=>32+2*i).join(' ')])
  cases.push([count+' functions of strings',defs(i=>`LEN("Q"+(STR$(X)+("A"+STR$(${i}))))`)+'\n100 A$="a"+STR$(1)\n'+
    list.map(i=>`${110+i} C$=(A$+"b")+("("+STR$(FN${letter(i)}(2))):IF LEFT$(C$,6)="a 1b( " THEN PRINT RIGHT$(C$,1);`).join('\n'),list.map(i=>i<10?6:7).join('')])
}
cases.forEach(([name,source,want],i)=>{
  if(i%shares!==share)return
  try{
    const r=run(source,{limit:2000e6})
    if(typeof want==='number')assert.deepEqual([r.code,r.line],[want,10])
    else want instanceof RegExp?assert.match(r.text,want):assert.equal(r.text,want)
    console.log(name+' passed')
  }catch(x){failed.push(name);console.log('FAIL '+name+': '+x.message)}
})
if(failed.length){console.log('Failed: '+failed.join(', '));process.exit(1)}
console.log('Share '+share+' of '+shares+' passed')
