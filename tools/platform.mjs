import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

export const root = resolve(import.meta.dirname, "..");
const { commit } = JSON.parse(readFileSync(resolve(root, "tecos.json"), "utf8"));

// A prepared checkout supplies the ABI, pinned TAS and emulator fixtures.
export const platform = resolve(process.env.TECOS_DIR ?? resolve(root, ".inputs/tecos"));
if (!existsSync(resolve(platform, ".git"))) {
  throw new Error(`No Tecos checkout at ${platform}. Set TECOS_DIR to the checkout at ${commit}.`);
}
const head = execFileSync("git", ["-C", platform, "rev-parse", "HEAD"], {
  encoding: "utf8",
}).trim();
if (head !== commit) throw new Error(`Tecos is at ${head}. Check out ${commit} in ${platform}.`);

export const tecos = (file) => import(pathToFileURL(resolve(platform, file)).href);
