// Qualification releases completed cases' large host-side card buffers.
// Guest execution, fixture sizes and assertions remain unchanged.
import { beforeEach, afterEach } from 'node:test';

if (typeof globalThis.gc !== 'function') throw new Error('qualification requires --expose-gc');
// Also release temporary assembler buffers before the first fixture.
beforeEach(() => globalThis.gc());
afterEach(() => globalThis.gc());
