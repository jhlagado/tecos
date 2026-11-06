// Synthetic layout scenarios, not compiled representative programs. Layout/I/O arithmetic only. No BASIC compiler or interpreter.
import {readFileSync} from 'node:fs';
export const workloads = [
  {name:'small', source:1024, lines:32, symbols:16, forward:16, image:2048},
  {name:'representative', source:16384, lines:512, symbols:128, forward:256, image:12288},
  {name:'dense-forward', source:16384, lines:512, symbols:128, forward:4096, image:12288},
  {name:'capacity', source:65536, lines:2048, symbols:256, forward:2048, image:24576},
];
for(const w of workloads){const bytes=readFileSync(new URL('../test/workloads/'+w.name+'.bas',import.meta.url));w.source=bytes.length;w.lines=bytes.toString().trimEnd().split('\n').length;w.forward=(bytes.toString().match(/GOTO /g)||[]).length;w.statementCount=w.lines+(bytes.toString().match(/:/g)||[]).length;w.dataItems=Math.ceil(w.lines/8);w.fnDefinitions=16;}
export function price(w, resident=16384, ceiling=0xb6e4) {
  const fixed=1024+128+512+256+768;
  // Explicit worst-case metadata reservations, independent of image bytes.
  const metadata=64+8*(w.dataItems??0)+8*(w.fnDefinitions??0)+64;
  const tables=4*w.lines+8*w.symbols+metadata;
  const read=Math.ceil(w.source/128), write=Math.ceil(w.image/128);
  return ['one-pass-fixups','two-scan-stream','three-scan-stream','fixups-plus-bitmap'].map(name=>{
    const scans=name==='three-scan-stream'?3:name==='two-scan-stream'?2:1;
    const retained=name.startsWith('one')||name.startsWith('fixups');
    const peak=resident+fixed+tables+(retained?w.image+11*w.forward:0)+(name==='fixups-plus-bitmap'?Math.ceil(w.image/8):0);
    const calls=scans*(read+2)+write+3; // open/close per scan, make/close/rename output
    return {workload:w.name,name,resident,ceiling,available:ceiling-0x100,sourceBytes:w.source,imageBytesAssumed:w.image,metadataReservation:metadata,peak,margin:ceiling-0x100-peak,sourceScans:scans,sourceReads:scans*read,outputWrites:write,metadataCalls:2*scans+3,temporaryRecords:write,ioSeconds:[1,5,20].map(ms=>({msPerCall:ms,seconds:calls*ms/1000})),cpuSeconds:null};
  });
}
export function run(){return {kind:'model-estimate-not-native-measurement',assumptions:{recordBytes:128,base:256,sourceWindow:1024,outputBuffer:128,scratch:512,fcbAndState:256,compilerStack:768,lineEntry:4,symbolEntry:8,pendingEntry:11,residentSensitivity:[12288,16384,20480,24576,28672],ceilings:[0xb6e4,0xb9a4],note:'I/O model excludes discovery probes, directory collision retries, verification reads and cleanup; lower bound on complete I/O, not a time ceiling. Source parsing/codegen CPU and actual output lengths unmeasured.'},rows:[12288,16384,20480,24576,28672].flatMap(r=>[0xb6e4,0xb9a4].flatMap(c=>workloads.flatMap(w=>price(w,r,c)))),normalization:workloads.map(w=>({workload:w.name,phase:'before-semantic-tables',indexBytes:8*w.lines,peakAt16KiB:16384+2688+8*w.lines,peakAt20KiB:20480+2688+8*w.lines,peakAt24KiB:24576+2688+8*w.lines,peakAt28KiB:28672+2688+8*w.lines,extraRawSequentialReads:Math.ceil(w.source/128),randomReadUpperBound:3*w.lines,canonicalWrites:Math.ceil(w.source/128),extraTemporaryRecords:Math.ceil(w.source/128),distinctReverseInsertionShiftBytes:8*w.lines*(w.lines-1)/2,arbitraryEditShiftBound:"8 * rawEditCount * peakRetainedLines; not bounded by retained count alone"})),errorThunks:[0,1,64].flatMap(count=>[8,12,16].map(bytes=>({count,bytesPerThunk:bytes,extraImageBytes:count*bytes}))),channelState:[0,2,10].map(channels=>({channels,baseChannelBytes:channels*180,maxOutputNameBytes:channels*12,sharedRenameScratch:channels?36:0,totalStateBytes:channels*192+(channels?36:0),runtimeCodeBytes:null})),runtime:[8192,12288,16384].map(resident=>({resident,userCode:12288,constants:2048,scalarCells:128*4,arrayData:2048,stringHeap:4096,control:1024,evaluation:320,cpuStack:768,gcScratch:64,arrayDescriptors:256,rootState:64,numericWorkspace:424,context:28,consoleInput:256,total:resident+12288+2048+512+2048+4096+1024+320+768+64+256+64+424+28+256,margin:0xb6e4-256-(resident+12288+2048+512+2048+4096+1024+320+768+64+256+64+424+28+256)}))};}
if(process.argv[1]&&import.meta.url===new URL(process.argv[1],'file:').href)console.log(JSON.stringify(run(),null,2));
