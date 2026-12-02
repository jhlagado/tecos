// Whether the module at `url` is the script node was started with. Both
// paths are resolved through symlinks, so a tool run as `node tools/x.mjs`
// through a linked tools directory still runs (node itself loads the
// module from its real path).

import { realpathSync } from "node:fs";
import { fileURLToPath } from "node:url";

export function isMain(url) {
  if (!process.argv[1]) return false;
  try {
    return realpathSync(process.argv[1]) === realpathSync(fileURLToPath(url));
  } catch {
    return false;
  }
}
