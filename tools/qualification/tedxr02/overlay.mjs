// Private runner projection. No CLI or
// compiler import is present here.
import { createHash } from 'node:crypto';
import { instrumentRunner } from './observe.mjs';

export const ORIGINAL = '715c6ef75a16ef37db774cfff1534700fead4537d9de7030265df973e4253f0c';
export const PROJECTED = '52ae5750403c7a19778508bbe821be1c10138c8df531f507c5d1c2ad81ba1a78';
const before = '    parts: Object.freeze(files.slice()),';
const after = '    nativeGlobalRecords: globalSymbolRecords(memory, symbols),\n' + before;
const sha = text => createHash('sha256').update(text).digest('hex');

export function projectRunner(source) {
  if (typeof source !== 'string' || sha(source) !== ORIGINAL)
    throw new Error('XR02_RUNNER_ORIGINAL');
  const observed = instrumentRunner(source);
  if (observed.split(before).length !== 2)
    throw new Error('XR02_FINAL_TABLE_ANCHOR');
  const projected = observed.replace(before, after);
  if (sha(projected) !== PROJECTED)
    throw new Error('XR02_RUNNER_PROJECTION');
  return projected;
}
