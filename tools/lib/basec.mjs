// The card's BASIC files from apps/basec: the programs in dist, which
// apps/basec/build.json records, and the listings in examples.

import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";

/** The path in ROOT of the BASIC file NAME. */
export const basecPath = (root, name) => resolve(root, "apps/basec", name.endsWith(".BAS") ? "examples" : "dist", name);

/** The BASIC file NAME: a program that isn't the recorded one is refused. */
export function basecBytes(root, name) {
  const bytes = readFileSync(basecPath(root, name));
  if (name.endsWith(".BAS")) return bytes;
  const want = JSON.parse(readFileSync(resolve(root, "apps/basec/build.json"), "utf8")).artifacts[name];
  const got = createHash("sha256").update(bytes).digest("hex");
  if (bytes.length !== want.bytes || got !== want.sha256) throw new Error(`apps/basec/dist/${name} has sha256 ${got}, build.json has ${want.sha256}`);
  return bytes;
}
