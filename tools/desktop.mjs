// Desktop Atom, the pinned clone's command line, as the reference for every
// output comparison. Sources are copied into a fresh temporary folder, so a
// run sees exactly the files it is given.

import { execFileSync } from "node:child_process";
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync, existsSync, readdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { ROOT } from "./tecos.mjs";

// The pinned commit, extracted by tools/prepare.mjs; the clone's branch tip is
// Thorium's own work and is never the reference.
export const ATOM_CLI = resolve(ROOT, "build/atom-pinned/bin/atom.mjs");

/**
 * Assemble `entry` from `files` (name to bytes) with desktop Atom and return
 * { ok, outputs: { NAME: Buffer }, stderr }. `outputs` are file names whose
 * suffixes choose the formats, as on the command line.
 */
export function desktopAtom(files, entry, outputs, { target, defines = {}, cli = ATOM_CLI } = {}) {
  const dir = mkdtempSync(join(tmpdir(), "thorium-atom-"));
  try {
    for (const [name, bytes] of Object.entries(files)) {
      mkdirSync(dirname(join(dir, name)), { recursive: true });
      writeFileSync(join(dir, name), bytes);
    }
    const d = Object.entries(defines).map(([k, v]) => `-D${k}=${v}`);
    const args = [cli, ...(target ? ["-t", target] : []), ...d, entry, ...outputs];
    let stderr = "";
    let ok = true;
    try {
      execFileSync(process.execPath, args, { cwd: dir, stdio: ["ignore", "pipe", "pipe"], maxBuffer: 1 << 26 });
    } catch (e) {
      ok = false;
      stderr = String(e.stderr ?? e.message);
    }
    const result = {};
    for (const name of outputs) if (existsSync(join(dir, name))) result[name] = readFileSync(join(dir, name));
    return { ok, outputs: result, stderr, files: readdirSync(dir) };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

/** Compare a machine output with desktop Atom's. A COM written by CP/M ends
 *  on a 128-byte record, so the machine's copy may carry padding past the
 *  desktop's length; padding is reported, never ignored silently. */
export function compareCom(machine, desktop) {
  if (!machine) return { same: false, reason: "no output on the machine" };
  const n = desktop.length;
  if (machine.length < n) return { same: false, reason: `machine output ${machine.length} bytes, desktop ${n}` };
  for (let i = 0; i < n; i += 1) {
    if (machine[i] !== desktop[i]) return { same: false, reason: `first difference at offset ${i}: ${machine[i]} against ${desktop[i]}` };
  }
  const padding = machine.length - n;
  if (padding >= 128) return { same: false, reason: `${padding} bytes past the desktop output` };
  return { same: true, padding, paddingBytes: [...new Set(machine.subarray(n))] };
}
