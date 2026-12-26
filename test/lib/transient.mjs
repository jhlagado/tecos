// The shell for application tests: A:SHELL.COM from programs/shell.asm, and
// the evidence that a machine runs it.

import assert from "node:assert/strict";
import { transientShell } from "../../tools/lib/starter.mjs";
import { ROOT, startupFile, volume } from "./fixtures.mjs";

export const SHELL_COM = await transientShell(ROOT);

/** IMAGE with A:SHELL.COM and a STARTUP.CMD of SHELL.COM, then LINES. */
export function withTransient(image, ...lines) {
  const a = volume(image, "A");
  a.write("SHELL.COM", SHELL_COM);
  a.write("STARTUP.CMD", startupFile("SHELL.COM", ...lines));
  return image;
}

/** True when M's prompt is SHELL.COM's: STPOS bit 0 set. */
export const transient = (m) => (m.read(m.sym("STPOS")) & 1) === 1;
