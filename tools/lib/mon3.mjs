// The card's MON-3 compatibility service and its client, MRUN, assembled by
// TAS from services/mon3/src. They are one pair, built together: MRUN asks for
// the service's client interface by version.

import { resolve } from "node:path";
import { assembleProgram } from "./assemble.mjs";
import { makeSvc } from "./svc.mjs";

/** The pair from the sources in ROOT: { service, runner }, the bytes of MON3.SVC and MRUN.COM. */
export async function mon3Files(root) {
  const src = resolve(root, "services/mon3/src");
  // Its own work folder: the regression tests' services/mon3.asm has the same name.
  const { file: service } = await makeSvc(resolve(src, "mon3.asm"), { work: resolve(root, "build/mon3") });
  const { bytes: runner } = await assembleProgram(resolve(src, "mrun.asm"));
  return { service, runner };
}
