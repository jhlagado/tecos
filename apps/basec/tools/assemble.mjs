// TAS.COM of apps/tas run on the host, for the tools that take the runtime's
// modules from their assembled bytes.
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {spawnSync} from 'node:child_process';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

const tas=fileURLToPath(new URL('../../tas/tools/tas.mjs',import.meta.url));
export const sha=b=>createHash('sha256').update(b).digest('hex');

// SOURCE, with INCLUDES as { 'NAME.ASM': text }, assembled as NAME.COM: its
// bytes, filled to whole records as a card holds them.
export function assemble(source,name='BAZC',includes={}){
 const dir=mkdtempSync(join(tmpdir(),'basec-'));
 try{
  for(const [file,text] of Object.entries({...includes,[name+'.ASM']:source}))writeFileSync(join(dir,file),text);
  const r=spawnSync(process.execPath,[tas,dir,name+'.ASM'],{encoding:'utf8'});
  if(r.status!==0)throw Error(name+': '+r.stdout+r.stderr);
  const com=readFileSync(join(dir,name+'.COM')),bytes=Buffer.alloc(Math.ceil(com.length/128)*128,0x1a);com.copy(bytes);
  return{bytes};
 }finally{rmSync(dir,{force:true,recursive:true});}
}
