"""Independent high-precision f32-function targets; no native implementation."""
import json,sys,mpmath as mp

def value(bits):
    sign=-1 if bits>>31 else 1;e=(bits>>23)&255;m=(bits&0x7fffff)|0x800000
    return sign*mp.mpf(m)*mp.power(2,e-150) if e else mp.mpf(0)
def encode(x):
    if not x:return 0
    sign=0x80000000 if x<0 else 0;x=abs(x)
    if x<mp.power(2,-126):
        q=mp.nint(x*mp.power(2,149));return sign+0x800000 if q>=2**23 else 0
    _,e=mp.frexp(x);e=int(e)-1;q=int(mp.nint(x*mp.power(2,23-e)))
    if q==2**24:q//=2;e+=1
    if e>127:return 'OVERFLOW'
    return sign+((e+127)<<23)+(q-2**23)
inputs=[0,0x00800000,0x00800001,0x3a800000,0x3f000000,0x3f7fffff,0x3f800000,0x3f800001,0x40000000,0x40490fdb,0x4b800000,0x7f7fffff,0xbf800000,0xff7fffff]
rows=[]
for name in ['sqrt','log','exp','sin','cos','tan','atan']:
    for bits in inputs:
        results=[]
        for precision in [100,200]:
            with mp.workdps(precision):
                x=value(bits)
                if (name=='sqrt' and x<0)or(name=='log' and x<=0):r='ILLEGAL QUANTITY'
                elif name=='exp' and x>100:r='OVERFLOW'
                elif name=='exp' and x< -200:r=0
                else:r=encode(getattr(mp,name)(x))
                results.append(r)
        if results[0]!=results[1]:raise RuntimeError('precision disagreement')
        rows.append({'function':name,'argumentBits':f'{bits:08x}','result':f'{results[0]:08x}' if isinstance(results[0],int)else results[0]})
for a,b in [(0xc0000000,0x40400000),(0xc0000000,0x3f000000),(0,0),(0,0xbf800000),(0x3f800000,0x7f7fffff),(0x3f800001,0x4b800000),(0x40000000,0x42fe0000),(0x40000000,0x43000000),(0x40000000,0xc2fc0000),(0x40000000,0xc2fe0000)]:
    results=[]
    for precision in [100,200]:
        with mp.workdps(precision):
            x,y=value(a),value(b)
            if x==0 and y<0:r='DIVISION BY ZERO'
            elif x<0 and y!=mp.floor(y):r='ILLEGAL QUANTITY'
            else:r=encode(mp.power(x,y))
            results.append(r)
    if results[0]!=results[1]:raise RuntimeError('power precision disagreement')
    rows.append({'function':'power','argumentBits':f'{a:08x}','rightBits':f'{b:08x}','result':f'{results[0]:08x}' if isinstance(results[0],int)else results[0]})
# Seed corpus only: no approximation proof; dense boundary search is a separate gate.
report={'kind':'proposed-f32-math-targets','mpmathVersion':mp.__version__,'decimalPrecisions':[100,200],'agreement':True,'rounding':'nearest ties even; finite FTZ; exact binary32 inputs','nativeExecutions':0,'coverage':'108 seed vectors including power; dense/adversarial boundary qualification still required','rows':rows}
with open(sys.argv[1],'w')as f:json.dump(report,f,indent=2);f.write('\n')
print(json.dumps({'vectors':len(rows),'precisionAgreement':True,'nativeExecutions':0}))
