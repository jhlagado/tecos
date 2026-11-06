// Host reference for the proposed numerical profile (f32 representation approved). Never delivered as Baza.
import {quantize} from './numeric-model.mjs';
const view=new DataView(new ArrayBuffer(4));
export class NumericError extends Error {constructor(code){super(code);this.code=code;}}
const fail=code=>{throw new NumericError(code);};
export function canonical(bits){bits>>>=0;const e=(bits>>>23)&255;return e===255?fail('ILLEGAL QUANTITY'):e===0?0:bits;}
export function ratio(bits){bits=canonical(bits);if(!bits)return {n:0n,d:1n};let n=BigInt((bits&0x7fffff)|0x800000),d=1n;const e=((bits>>>23)&255)-150;if(e>=0)n<<=BigInt(e);else d<<=BigInt(-e);return {n:bits>>>31?-n:n,d};}
function nearest(n,d){let q=n/d,r=n%d;if(r*2n>d||(r*2n===d&&(q&1n)))q++;return q;}
export function rounded(n,d=1n){if(d<0n){n=-n;d=-d;}if(d===0n)return fail('DIVISION BY ZERO');if(n===0n)return 0;const sign=n<0n?0x80000000:0,mag=n<0n?-n:n;if((mag<<126n)<d){const q=nearest(mag<<149n,d);return q>=(1n<<23n)?(sign+0x800000)>>>0:0;}const q=quantize(n,d,24,'even'),x=Number(q.n)/Number(q.d);if(Math.abs(x)>=2**128)return fail('OVERFLOW');view.setFloat32(0,x,true);return canonical(view.getUint32(0,true));}
export function parseDecimal(text,{prefix=false}={}){
 if(text.length>255)return fail('STRING TOO LONG');const s=text.replace(/ /g,'');
 const m=s.match(/^[+-]?(?:\d*(?:\.\d*)?)(?:E[+-]?\d*)?/);
 if(!m)return prefix?0:fail('SYNTAX');if(!prefix&&m[0].length!==s.length)return fail('SYNTAX');
 let raw=m[0],negative=raw[0]==='-';if(/^[+-]/.test(raw))raw=raw.slice(1);
 const [mant,ex='0']=raw.split('E'),dot=mant.indexOf('.'),digits=mant.replace('.',''),nonzero=digits.replace(/^0+/,'');if(!nonzero)return 0;
 let e=/^[+-]?\d+$/.test(ex)?BigInt(ex):0n;e-=BigInt(dot<0?0:mant.length-dot-1);
 const order=e+BigInt(nonzero.length-1);if(order>39n)return fail('OVERFLOW');if(order< -39n)return 0;
 let n=BigInt(nonzero),d=1n;if(e>=0n)n*=10n**e;else d=10n**(-e);return rounded(negative?-n:n,d);
}
export function number(bits){const q=ratio(bits);return Number(q.n)/Number(q.d);}
export function floorInteger(bits){const {n,d}=ratio(bits);return n/d-(n<0n&&n%d!==0n?1n:0n);}
export function signed16(bits){const n=floorInteger(bits);if(n< -32768n||n>32767n)return fail('ILLEGAL QUANTITY');return Number(n);}
export function unsigned(bits,max){if(ratio(bits).n<0n)return fail('ILLEGAL QUANTITY');const n=floorInteger(bits);if(n>BigInt(max))return fail('ILLEGAL QUANTITY');return Number(n);}
export function binary(op,a,b){const x=ratio(a),y=ratio(b);if(op==='add')return rounded(x.n*y.d+y.n*x.d,x.d*y.d);if(op==='sub')return rounded(x.n*y.d-y.n*x.d,x.d*y.d);if(op==='mul')return rounded(x.n*y.n,x.d*y.d);if(op==='div')return rounded(x.n*y.d,x.d*y.n);return fail('INTERNAL ERROR');}
function compare10(n,d,e){return e>=0?n-d*10n**BigInt(e):n*10n**BigInt(-e)-d;}
export function format(bits){const {n,d}=ratio(bits);if(n===0n)return ' 0';const mag=n<0n?-n:n;let e=Math.floor(Math.log10(Number(mag)/Number(d)));while(compare10(mag,d,e)<0n)e--;while(compare10(mag,d,e+1)>=0n)e++;
 const scale=6-e;let a=mag,b=d;if(scale>=0)a*=10n**BigInt(scale);else b*=10n**BigInt(-scale);let digits=nearest(a,b).toString();if(digits.length===8){e++;digits=digits.slice(0,-1);}digits=digits.padStart(7,'0');let text;
 if(e< -2||e>=7){const rest=digits.slice(1).replace(/0+$/,'');text=digits[0]+(rest?'.'+rest:'')+'E'+(e<0?'-':'+')+Math.abs(e).toString().padStart(2,'0');}
 else {const at=e+1;text=at<=0?'.'+'0'.repeat(-at)+digits:at>=digits.length?digits+'0'.repeat(at-digits.length):digits.slice(0,at)+'.'+digits.slice(at);if(text.includes('.'))text=text.replace(/0+$/,'').replace(/\.$/,'');}
 return (n<0n?'-':' ')+text;
}
export function random(state,arg,refresh=0){arg=canonical(arg);const x=number(arg);if(x<0){state=((arg&0x7fffffff)^0xa5a5a5a5)>>>0;if(!state)state=1;}else if(x===0){state=(state^((refresh&255)<<24))>>>0;if(!state)state=1;}state^=state<<13;state^=state>>>17;state^=state<<5;state>>>=0;return {state,bits:rounded(BigInt(state>>>8),1n<<24n)};}

// Conversion precedes delimiter validation in INPUT/READ. Caller stores bits
// (including type/range conversion) before acting on trailingJunk.
export function numericField(text){const bits=parseDecimal(text,{prefix:true});let trailingJunk=false;try{parseDecimal(text);}catch(e){if(e.code!=='SYNTAX')throw e;trailingJunk=true;}return {bits,trailingJunk};}
