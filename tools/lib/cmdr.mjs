// Commander, CMDR.COM, assembled by TAS from apps/cmdr/src.

import { cpSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { assembleProgram } from "./assemble.mjs";

/** CMDR.COM's bytes and symbols from the sources in ROOT. */
export async function cmdrProgram(root) {
  // The sources include abi.inc by its bare name, so it is copied beside them.
  const dir = mkdtempSync(resolve(tmpdir(), "cmdr-"));
  try {
    cpSync(resolve(root, "apps/cmdr/src"), dir, { recursive: true });
    cpSync(resolve(root, "src/abi.inc"), resolve(dir, "abi.inc"));
    return await assembleProgram(resolve(dir, "cmdr.asm"));
  } finally {
    rmSync(dir, { force: true, recursive: true });
  }
}
