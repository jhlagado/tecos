// The card as Tecos presents it: card blocks overlaid with the dirty
// lines its cache still holds. From ABI 6.11 a block that has received
// fewer than four records stays in the cache across later calls, so a
// file read straight from the card image can be older than the one the
// guest reads back. Timing is unaffected: this is a host-side view.
const word = (bank, at) => (bank[at] | bank[at + 1] << 8 | bank[at + 2] << 16 | bank[at + 3] << 24) >>> 0;

/** The dirty cache lines of M as [lba, 512 bytes] pairs. */
export function heldLines(m) {
  let ctab, cdirty, lines;
  try {
    ctab = m.sym('CTAB');
    cdirty = m.sym('CDIRTY');
    lines = m.sym('NLINES');
  } catch {
    return [];
  }
  const bank = m.expand ? m.expand[1] : m.banks?.[0];
  if ([ctab, cdirty, lines].includes(undefined) || !bank) return [];
  const held = [];
  for (let line = 0; line < lines; line++) {
    if (bank[cdirty - 0x8000 + line]) held.push([word(bank, ctab - 0x8000 + 4 * line), bank.subarray(line * 512, line * 512 + 512)]);
  }
  return held;
}

/**
 * Forget the clean cache lines of M that hold BLOCKS, as an eviction
 * would, so the next read of one reaches the card.
 */
export function dropLines(m, blocks) {
  const ctab = m.sym('CTAB') - 0x8000, cdirty = m.sym('CDIRTY') - 0x8000, bank = m.expand ? m.expand[1] : m.banks[0];
  for (let line = 0; line < m.sym('NLINES'); line++)
    if (!bank[cdirty + line] && blocks.has(word(bank, ctab + 4 * line))) bank.fill(255, ctab + 4 * line, ctab + 4 * line + 4);
}

/**
 * A volume whose reads see the held lines of the running machine, set
 * through live(m). A read lays the lines on the card, reads and puts the
 * card bytes back before returning, so the guest never sees the change.
 * Writes and other members go straight to the card volume. With OVERLAY
 * false every read sees the card alone, as a power cut would leave it.
 */
export function heldVolume(volume, card, drive, overlay = true) {
  const store = volume(card, drive);
  if (!overlay) return { disk: store, live: m => m };
  let machine = null;
  const reads = new Set(['read', 'list', 'find', 'freeBytes']);
  const disk = new Proxy(store, {
    get(target, key) {
      const value = Reflect.get(target, key);
      if (typeof value !== 'function') return value;
      if (!machine || !reads.has(key)) return value.bind(target);
      return (...args) => {
        const held = heldLines(machine);
        const saved = held.map(([lba]) => card.slice(lba * 512, lba * 512 + 512));
        held.forEach(([lba, bytes]) => card.set(bytes, lba * 512));
        try {
          const result = value.apply(target, args);
          return result instanceof Uint8Array ? Uint8Array.from(result) : result;
        } finally {
          held.forEach(([lba], i) => card.set(saved[i], lba * 512));
        }
      };
    },
  });
  return { disk, live: m => (machine = m) };
}

/**
 * Cut power to M now: boot a copy of CARD as it stands and compare every
 * file of DRIVE with the files Tecos presents, its held lines included.
 * Returns the card at the cut and the names whose contents differ.
 */
export function powerCut(m, card, drive, { boot, volume }, options) {
  const cut = card.slice(), want = card.slice();
  for (const [lba, bytes] of heldLines(m)) want.set(bytes, lba * 512);
  const after = cut.slice();
  boot(after, options);
  const expected = volume(want, drive), seen = volume(after, drive);
  const names = expected.list().map(f => f.name).sort();
  const differ = names.filter(name => !seen.find(name) ||
    !Buffer.from(seen.read(name)).equals(Buffer.from(expected.read(name))));
  const extra = seen.list().map(f => f.name).filter(name => !names.includes(name));
  return { cut, names, differ: [...differ, ...extra] };
}
