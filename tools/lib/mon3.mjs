// The card's MON-3 compatibility service, assembled by TAS from
// services/mon3/src. The ROM starts .MN3 programs under it.

import { resolve } from "node:path";
import { makeSvc } from "./svc.mjs";

/** MON3.SVC's bytes from the sources in ROOT. */
export async function mon3Service(root) {
  // Its own work folder: the regression tests' services/mon3.asm has the same name.
  return (await makeSvc(resolve(root, "services/mon3/src/mon3.asm"), { work: resolve(root, "build/mon3") })).file;
}
