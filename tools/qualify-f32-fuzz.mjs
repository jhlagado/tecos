// Differential fuzz of f32 assignments: random programs of 40 assignments
// to f32 variables, over f32 and integer scalars and literals with + - * /
// and ^, negation, brackets and the functions of one f32, each printed, errors trapped and printed with
// their code. Two BAZC builds, the first the reference, must print the same
// text for every program.
//
//   node tools/qualify-f32-fuzz.mjs TECOS_ROOT PACKET REFERENCE.COM CANDIDATE.COM [SEED] [ROUNDS]
import {readFileSync} from 'node:fs';
import {createHarness} from './tecos-harness.mjs';
const [root,packet,a,b,seedArg,rounds]=process.argv.slice(2);
const h=await createHarness(root,packet);
let seed=Number(seedArg||1);const rnd=()=>{seed=(seed*1103515245+12345)&0x7fffffff;return seed/0x80000000;};
const pick=xs=>xs[Math.floor(rnd()*xs.length)];
const leaf=()=>pick(['Y','Z','W','V','X','I%','J%','1','2.5','.1','3','1E30','0','32767','-4'.slice(1)]);
function expr(d){if(d<=0||rnd()<0.3)return leaf();const r=rnd();
 if(r<0.12)return '-'+expr(d-1);if(r<0.22)return '('+expr(d-1)+')';
 if(r<0.36)return pick(['ABS','SGN','INT','SQR','SIN','COS','TAN','ATN','EXP','LOG','RND'])+'('+expr(d-1)+')';
 return expr(d-1)+pick(['+','-','*','/','+','-','*','^'])+expr(d-1);}
// Statements: f32 and integer assignments, and IF conditions with
// relations and logic, each printing what it did.
const rel=()=>expr(2)+pick(['=','<','>','<=','>=','<>'])+expr(2);
function cond(){const r=rnd();if(r<0.5)return rel();if(r<0.8)return rel()+pick([' AND ',' OR '])+rel();return pick(['NOT ',''])+expr(2);}
function program(){const lines=['10 ON ERROR GOTO 900','20 Y=1.5:Z=-2.25:W=3E20:V=0:X=7:I%=7:J%=-3:K%=0'];
 for(let i=0;i<40;i++){const n=100+i*10,r=rnd();
  if(r<0.25){lines.push(n+' IF '+cond()+' THEN PRINT "T"; ELSE PRINT "F";');continue;}
  const t=r<0.4?pick(['I%','J%','K%']):pick(['X','Y','Z','V','W']);
  const e=rnd()<0.3?t+pick(['+','-','*','/'])+expr(2):rnd()<0.15?expr(2)+pick([' MOD ','\\',' AND ',' OR '])+expr(2):expr(3);
  lines.push(n+' '+t+'='+e+':PRINT '+t+';');}
 lines.push('800 PRINT:END','900 PRINT "E";ERR;:RESUME NEXT');return lines.join('\n')+'\n';}
function run(com,src){const card=h.card(),v=h.volume(card);v.write('BAZC.COM',readFileSync(com));v.write('BAZC.RTL',readFileSync(com.replace(/\.COM$/,'.RTL')));v.write('F.BAS',Buffer.from(src),{text:true});
 let m=h.boot(card);const o=m.command('BAZC F',{maxCycles:900000000});if(!/COM written/.test(o))return 'COMPILE '+o.replace(/[\b|\/\\-]/g,'').slice(-60);v.erase('BAZC.COM');m=h.boot(card);return m.command('F',{maxCycles:900000000});}
let same=0;
for(let r=0;r<Number(rounds||5);r++){const src=program();const x=run(a,src),y=run(b,src);
 if(x===y)same++;else{console.log('DIFFERENT, round',r);console.log(src);console.log('A:',JSON.stringify(x));console.log('B:',JSON.stringify(y));process.exit(1);}}
console.log(JSON.stringify({rounds:Number(rounds||5),same}));
