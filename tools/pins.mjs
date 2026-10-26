// The pins: the product's build (build.json) and what the study measures
// against (study.json), in the one shape the study's tools read.

import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const BUILD = JSON.parse(readFileSync(resolve(ROOT, "build.json"), "utf8"));
const STUDY = JSON.parse(readFileSync(resolve(ROOT, "study.json"), "utf8"));
export const PINS = {
  ...STUDY,
  atom: { ...BUILD.atom, artifacts: { "ATOM.COM": STUDY.references["ATOM.COM"] } },
  edit: { ...BUILD.edit, artifacts: { "EDIT.COM": STUDY.references["EDIT.COM"] } },
  artifacts: BUILD.artifacts,
};
