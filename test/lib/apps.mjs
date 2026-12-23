// TED and the card's TAS as the tests read them: { path, skip }, as a pinned
// input is. TED is assembled from apps/ted/src once a process.

import { address } from "./inputs.mjs";
import { ROOT } from "./fixtures.mjs";
import { tasPath, tasProgram } from "../../tools/lib/tas.mjs";
import { tedFiles } from "../../tools/lib/ted.mjs";

const files = await tedFiles(ROOT);
tasProgram(ROOT); // refuses a TAS.COM that isn't the recorded one

export const TED = { path: files.com, skip: false };
export const TED_SYM = { path: files.map, skip: false };
export const CARD_TAS = { path: tasPath(ROOT), skip: false };

/** The address of TED's LABEL. */
export const tedAddress = (label) => address(TED_SYM, label);
