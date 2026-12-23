// Exact rational storage experiment only. Not historical BASIC arithmetic,
// not a compiler, and not evidence of Z80 speed or ROM conformance.
export function quantize(n,d,p,rule='half-up'){
 if(d<=0n)throw Error('positive denominator required');
 if(n===0n)return {n:0n,d:1n};
 const neg=n<0n;if(neg)n=-n;
 let e=n.toString(2).length-d.toString(2).length;
 const ge=k=>k>=0?n>=d*(1n<<BigInt(k)):n*(1n<<BigInt(-k))>=d;
 if(!ge(e))e--;while(ge(e+1))e++;
 const shift=p-1-e;
 let a=n,b=d;if(shift>=0)a<<=BigInt(shift);else b<<=BigInt(-shift);
 let q=a/b;const rem=a%b;
 if(rem*2n>b||(rem*2n===b&&(rule==='half-up'||q%2n!==0n)))q++;
 let num=q,den=1n;if(shift>=0)den<<=BigInt(shift);else num<<=BigInt(-shift);
 return {n:neg?-num:num,d:den};
}
const str=x=>`${x.n}/${x.d}`;
const integer=x=>x.n/x.d;
export function experiment(){
 const inputs=[['2^24+1',16777217n,1n],['1+2^-32 (f40 storage tie)',(1n<<32n)+1n,1n<<32n],['1+2^-33',(1n<<33n)+1n,1n<<33n],['2^31+1',2147483649n,1n],['-1.25',-5n,4n]];
 return {kind:'exact-rational-storage-and-operation-count-model',nativeExecuted:0,historicalOracleExecuted:0,
 vectors:inputs.map(([label,n,d])=>({label,exact:`${n}/${d}`,f40StorageHalfUp:str(quantize(n,d,32)),f32StorageTiesEven:str(quantize(n,d,24,'even')),f64StorageTiesEven:str(quantize(n,d,53,'even'))})),
 losses:{f32BigInteger:Number(integer(quantize(16777217n,1n,24,'even'))),f40BigInteger:Number(integer(quantize(16777217n,1n,32)))},
 resources:[24,32,53].map(p=>({significandBits:p,scalarBytes:p===24?4:p===32?5:8,thousandScalars:p===24?4000:p===32?5000:8000,bitSerialMultiplyTerms:p*p,divisionPrecisionSteps:p})),
 caveat:'p*p and p are simple bit-serial operation counts, not machine cycles; packed f40 exponent/range and source-specific guard/intermediate rules are not executed by this quantizer. f64 compatibility layer must round at historical boundaries and reproduce extended arithmetic/formatting; f32 cannot recover lost precision.'};
}
if(process.argv[1]&&import.meta.url===new URL(process.argv[1],'file:').href)console.log(JSON.stringify(experiment(),null,2));
