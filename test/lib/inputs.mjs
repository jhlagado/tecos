// Application inputs that live outside this repository, pinned by SHA-256 in
// test/inputs.json. Each comes from its environment variable, .inputs/, then its legacy default
// path beside this repository, where `npm run inputs` fetches it
// from the repository and commit its entry names. A file is pinned by its own hash; a directory
// by the hash of "sha256  path" lines for every file under its listed
// folders, sorted by path. A hash mismatch fails the test. A missing input
// skips it, or fails it when STRICT=1.

import { existsSync, readFileSync, statSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT } from "./fixtures.mjs";
import { inputExists, located } from "../../tools/lib/pins.mjs";
import { digest } from "./digest.mjs";

const MANIFEST = JSON.parse(readFileSync(resolve(ROOT, "test/inputs.json"), "utf8")).inputs;
export const STRICT = process.env.STRICT === "1";

export { digest };

// TIMES.COM as the pinned BASEC.COM and BASEC.RTL compile programs/TIMES.BAS.
// It moves with them, since it carries BASEC's runtime.
export const TIMES_COM = "a03a1bee5767f42281dc3636245b377c12265c22c4ed140f9f823ac2b1b5e61d";

/**
 * The pinned input `name`: { path, skip, problem }. Pass `skip` to test()
 * and call check() first thing in the test body.
 */
export function pinned(name) {
  const entry = MANIFEST[name];
  if (!entry) throw new Error(`test/inputs.json has no input ${name}`);
  const path = located(ROOT, name, entry);
  const found = existsSync(path) && (entry.tree ? statSync(path).isDirectory() : statSync(path).isFile());
  if (!found) {
    const why = `no ${name} at ${path} (set ${entry.env}, or STRICT=1 to fail)`;
    if (inputExists(path)) return { path, skip: false, problem: why };
    return STRICT ? { path, skip: false, problem: why } : { path, skip: why };
  }
  const got = digest(entry, path);
  const problem = got === entry.sha256 ? undefined : `${name} at ${path} has sha256 ${got}, pinned ${entry.sha256}`;
  return { path, skip: false, problem };
}

/** Fail the test when the input is missing under STRICT=1 or does not match its pin. */
export function check(input) {
  if (input.problem) throw new Error(input.problem);
}

/**
 * Inputs a test reads together, as one: skipped while any of them is, failing
 * check() on the first problem, at the first input's path.
 */
export function together(...inputs) {
  const skip = inputs.map((i) => i.skip).find(Boolean) ?? false;
  return { path: inputs[0].path, skip, problem: inputs.map((i) => i.problem).find(Boolean) };
}

const tables = new Map();

/**
 * The address of LABEL in the pinned symbol file SYM, which holds one
 * "HHHH NAME" line a label, as TAS writes it. Undefined while SYM is skipped
 * or fails its pin, so that check() reports it first.
 */
export function address(sym, label) {
  if (sym.skip || sym.problem) return undefined;
  let table = tables.get(sym.path);
  if (!table) {
    table = new Map();
    for (const line of readFileSync(sym.path, "latin1").split(/\r?\n/).filter(Boolean)) {
      const [, hex, name] = line.match(/^([0-9A-F]{4}) (\S+)$/) ?? [];
      if (!name) throw new Error(`${sym.path}: not a symbol line: ${line}`);
      table.set(name, parseInt(hex, 16));
    }
    tables.set(sym.path, table);
  }
  if (!table.has(label)) throw new Error(`${sym.path} has no ${label}`);
  return table.get(label);
}
