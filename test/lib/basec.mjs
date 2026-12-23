// The card's BASIC files as the tests read them: { path, skip }, as a pinned
// input is.

import { ROOT } from "./fixtures.mjs";
import { basecBytes, basecPath } from "../../tools/lib/basec.mjs";

const file = (name) => {
  basecBytes(ROOT, name); // refuses a program that isn't the recorded one
  return { path: basecPath(ROOT, name), skip: false };
};

export const BASE = file("BASE.COM");
export const BASEC = file("BASEC.COM");
export const RTL = file("BASEC.RTL");
export const BOUNCE = file("BOUNCE.BAS");
export const LIFE = file("LIFE.BAS");
