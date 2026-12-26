// The build under test: the files it left in build/live, and where the
// names of build/map.json are in memory.
import { readFileSync as read } from 'node:fs';
import { resolve } from 'node:path';

const { debug, editor } = JSON.parse(read('build/map.json'));
const WINDOW = 13 * 256;        // the bank window, below the Editor's common part
const FILES = ['LIVE.SVC', 'LIVEDBG.SVC', 'LIVEED.SVC', 'LIVEOV1.SVC', 'LIVEOV2.SVC', 'LIVEOV3.SVC', 'LIVEOV4.SVC',
  'LIVEDSK.SVC', 'LIVESAV.SVC', 'LIVE.HLP'];

/** The folder that holds the other programs, apps. */
export const apps = resolve(import.meta.dirname, '../..');
/** The starter card. */
export const starter = () => new Uint8Array(read(resolve(apps, '../dist/starter.img')));

export const built = name => read('build/live/' + name);
// The size in memory, from the header: the image and the room after it.
const pages = name => Math.ceil((built(name).readUInt16LE(6) + built(name).readUInt16LE(8)) / 256);
export const debugPages = pages('LIVEDBG.SVC'), editorPages = WINDOW / 256 + pages('LIVEED.SVC');

/** NAME's place from the Debugger's header. */
export const inDebug = name => debug[name] - 256;
/** NAME's place from the start of the bank window, for the common part. */
export const inEditor = name => editor[name] - 256 + WINDOW;
/** NAME's place from the start of bank N. */
export const inBank = (n, name) => editor[name] - editor['OV' + n];

export function install(disk) {
  for (const file of FILES) disk.write(file, built(file));
}
