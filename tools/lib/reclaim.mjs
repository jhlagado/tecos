// Qualification releases completed cases' large host-side card buffers.
// Guest execution, fixture sizes and assertions remain unchanged.
import { afterEach } from 'node:test';

if (typeof globalThis.gc !== 'function') throw new Error('qualification requires --expose-gc');
afterEach(() => globalThis.gc());
