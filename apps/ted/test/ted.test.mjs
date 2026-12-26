// TED on Tecos, one test for each group of cases. Build Tecos first.
import assert from 'node:assert/strict'
import {execFile} from 'node:child_process'
import {describe,test} from 'node:test'
const root=new URL('..',import.meta.url),groups={
  bigos:'a file larger than memory',bindos:'a missing backing file',edos:'editing keys',failos:'card reads that fail',
  langos:'build keys and the remembered root',loados:'the end of a file and bad bytes',moveos:'moving the cursor',
  rowos:'drawing on each display',saveos:'Save',selos:'selection and clipboard'
}
describe('TED',{concurrency:3},()=>{
  for(const [name,title] of Object.entries(groups))test(title,()=>new Promise((done,fail)=>
    execFile(process.execPath,['--max-old-space-size=250','test/'+name+'.mjs','../../build/ted/TED.COM'],{cwd:root,maxBuffer:1e8},(error,out,err)=>
      error?fail(new assert.AssertionError({message:(out+err).slice(-3000)})):done())))
})
