// The card's TAS.COM: apps/tas/dist/TAS.COM, as apps/tas/build.json records it.

import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";

/** The path of the card's TAS.COM in ROOT. */
export const tasPath = (root) => resolve(root, "apps/tas/dist/TAS.COM");

/** The card's TAS.COM: a file that isn't the recorded one is refused. */
export function tasProgram(root) {
  const bytes = readFileSync(tasPath(root));
  const want = JSON.parse(readFileSync(resolve(root, "apps/tas/build.json"), "utf8")).artifacts["TAS.COM"];
  const got = createHash("sha256").update(bytes).digest("hex");
  if (bytes.length !== want.bytes || got !== want.sha256) throw new Error(`apps/tas/dist/TAS.COM has sha256 ${got}, build.json has ${want.sha256}`);
  return bytes;
}
