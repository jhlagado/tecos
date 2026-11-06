import {quantize} from './numeric-model.mjs';
const formats=[{name:'f32',bits:32,e:8,p:24,bias:127,top:254,round:'even'},{name:'B32-range',bits:32,e:8,p:24,bias:129,top:255,round:'half-up'},{name:'B32-p25',bits:32,e:7,p:25,bias:64,top:127,round:'even'},{name:'B32-p26',bits:32,e:6,p:26,bias:32,top:63,round:'even'},{name:'historical-f40',bits:40,e:8,p:32,bias:129,top:255,round:'half-up'}];
const asNumber=q=>Number(q.n)/Number(q.d);
function classify(n,d,f){const q=quantize(n,d,f.p,f.round);if(q.n===0n)return 'zero';let a=q.n<0n?-q.n:q.n;let e=a.toString(2).length-q.d.toString(2).length;const ge=k=>k>=0?a>=q.d*(1n<<BigInt(k)):a*(1n<<BigInt(-k))>=q.d;if(!ge(e))e--;return e<1-f.bias?'underflow-to-zero':e>f.top-f.bias?'overflow':'normal';}
const rows=formats.map(f=>{
 let total={n:0n,d:1n};const cent=quantize(1n,100n,f.p,f.round);
 for(let i=0;i<10000;i++)total=quantize(total.n*cent.d+cent.n*total.d,total.d*cent.d,f.p,f.round);
 const start=16777216n;const advanced=quantize(start+1n,1n,f.p,f.round);
 return {...f,minNormalExponent:1-f.bias,maxNormalExponent:f.top-f.bias,guaranteedDecimalDigits:Math.floor((f.p-1)*Math.log10(2)),approxDecimalPrecision:f.p*Math.log10(2),exactIntegerThrough:2**f.p,rangeProbes:[['1e10',10n**10n,1n],['1e30',10n**30n,1n],['1e-30',1n,10n**30n],['1e-38',1n,10n**38n],['2^-128',1n,1n<<128n]].map(([label,n,d])=>({label,status:classify(n,d,f)})),thousandNumericCells:f.bits/8*1000,loopAt2To24Next:asNumber(advanced),repeatedCents10000:{value:asNumber(total),errorFrom100:asNumber(total)-100},warnings:'Quantization model, not historical arithmetic or native custom-format implementation. No estimated Z80 size/speed is inferred from packed width.'};
});
console.log(JSON.stringify({kind:'BASIC-format-tradeoff-model',iterations:10000,formats:rows},null,2));
