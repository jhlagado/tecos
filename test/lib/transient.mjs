// The transient prompt for application tests: A:SHELL.COM from
// programs/shell.asm in SHELL.SVC's place, and the evidence that a machine
// runs it rather than a resident shell.

import { transientShell } from "../../tools/transient.mjs";
import { startupFile, volume } from "./fixtures.mjs";

export const SHELL_COM = await transientShell();

/** IMAGE with A:SHELL.COM and a STARTUP.CMD of SHELL.COM, then LINES. */
export function withTransient(image, ...lines) {
  const a = volume(image, "A");
  a.write("SHELL.COM", SHELL_COM);
  a.write("STARTUP.CMD", startupFile("SHELL.COM", ...lines));
  return image;
}

/** Counts M's reloads of A:SHELL.COM after a program ends; returns the count's reader. */
export function reloads(m) {
  const load = m.sym("tsLoad");
  const step = m.step.bind(m);
  let n = 0;
  m.step = () => {
    if (m.pc === load) n++;
    return step();
  };
  return () => n;
}

/** The names of M's resident services, lowest page first (as test/lib/shell.mjs's owners). */
function residents(m) {
  const out = [];
  for (let p = m.read(m.sym("SVCHEAD")); p; p = m.read((p << 8) + 8)) out.push(String.fromCharCode(...Array.from({ length: 8 }, (_, i) => m.read((p << 8) + 17 + i))).trim());
  return out;
}

/** True when M's prompt is the transient: STPOS bit 0 set and no SHELL page resident. */
export const transient = (m) => (m.read(m.sym("STPOS")) & 1) === 1 && !residents(m).includes("SHELL");
