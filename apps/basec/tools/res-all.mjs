// Every check of build/packed.com, one after another.
// node tools/res-all.mjs TECOS TAS TAS.COM
// The timed walks of res-latency are run by hand, as they take longer and
// report times.
import {spawnSync} from 'node:child_process'
const [tecos,tas,com]=process.argv.slice(2)
const runs=[
  ['depth'],['parts',tas,com],['test',tecos,tas,com],['editor',tecos,tas,com],['quit',tecos],['equal',tecos],['stack',tecos],
  ['switch',tecos],['files',tecos],['errors',tecos,'texts'],['errors',tecos,'full'],['maths',tecos],
  ['bind',tecos,'200'],['capacity',tecos],['games',tecos],['play',tecos],['play',tecos,'CAVERND'],['card',tecos],
  ['qualify',tecos],['watch',tecos],['watch',tecos,'0/1','compiled'],['parity',tecos,'0/3'],['parity',tecos,'1/3'],['parity',tecos,'2/3'],
  ['parity',tecos,'0/3','compiled'],['parity',tecos,'1/3','compiled'],['parity',tecos,'2/3','compiled'],['seam',tecos],
  ['break',tecos],['break',tecos,'0/1','compiled'],['leftover',tecos],['leftover',tecos,'0/1','compiled']
]
const failed=[]
for(const [name,...args] of runs){
  const from=Date.now(),{status}=spawnSync(process.execPath,['--max-old-space-size=200','tools/res-'+name+'.mjs',...args],{stdio:'inherit'})
  console.log((status===0?'ok   ':'FAIL ')+name+' '+Math.round((Date.now()-from)/1000)+' s')
  if(status!==0)failed.push(name)
}
console.log(failed.length?'Failed: '+failed.join(', '):'All '+runs.length+' passed')
process.exit(failed.length?1:0)
