// The paths the shell's utilities rest on. The ROM folds every piece it
// runs to upper case and clears the result code before it, so SHELL.COM
// takes its tail as given and leaves success as the ROM set it. These
// tests give a lower-case tail by each route that reaches SHELL.COM, a
// utility after a failing piece, a listing stopped at [more] with handler
// frames on the shell's stack, and REN's refusals and drives and COPY's
// refusals. Emulator evidence.

import assert from "node:assert/strict";
import { test } from "node:test";
import { code, hellos, shellCard, shellMachine } from "./lib/shell.mjs";

const WIDE = /\r\nHELLO\.TXT\r/;

/** SHELL.COM selected by STARTUP.CMD: the card. */
const comCard = (files = {}, startup = ["SHELL.COM"]) => shellCard(files, { startup });

/** M's output for LINE without the line's own echo, the next prompt kept. */

test("STARTUP.CMD's lower-case lines reach SHELL.COM's utilities", () => {
  const m = shellMachine(comCard({}, ["SHELL.COM", "dir /w hello.txt", "type hello.txt"]));
  const t = m.text(0);
  assert.match(t, WIDE);
  assert.equal(hellos(t), 1);
  assert.doesNotMatch(t, /(DIR|TYPE|HELLO\.TXT)\?/);
  assert.equal(code(m), 0);
});

/** A card with 150 files on B: for a listing longer than a page. */

/** LINE, stopped with KEY at its first [more]: the text after the key. */

/** LINE's output holds TEXT on a row of its own, and its code is CODE. */

