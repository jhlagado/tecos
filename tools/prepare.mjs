#!/usr/bin/env node
// Rebuild everything the gates rest on from the pins, and check every hash:
//   build/tec-os         TEC-OS at the pinned commit, its debug80 ROM built
//   upstream/atom, edit  the clones, on branch thorium (made if missing)
//   build/atom           ATOM.COM, its listing and symbols, and the census
//   build/edit           EDIT.COM, its listing and the census
//
//   node tools/prepare.mjs
//
// The shared checkouts are only read: git archive for TEC-OS, git clone for
// Atom and Edit. Nothing is built inside them.

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, symlinkSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const PINS = JSON.parse(readFileSync(resolve(ROOT, "pins.json"), "utf8"));
const home = (p) => p.replace(/^~/, homedir());
const sh = (cmd, args, opts = {}) => execFileSync(cmd, args, { stdio: ["ignore", "pipe", "inherit"], ...opts }).toString();
const sha256 = (path) => createHash("sha256").update(readFileSync(path)).digest("hex");
const check = (path, want, what) => {
  const got = sha256(path);
  if (got !== want) throw new Error(`${what}: ${got}, pinned ${want}`);
  console.log(`${what}: ${got.slice(0, 16)} as pinned`);
};

// TEC-OS
const tecos = resolve(ROOT, "build/tec-os");
if (!existsSync(resolve(tecos, "host/machine.mjs"))) {
  mkdirSync(tecos, { recursive: true });
  const tar = execFileSync("git", ["-C", home(PINS.tecos.repository), "archive", PINS.tecos.commit], { maxBuffer: 1 << 30 });
  execFileSync("tar", ["-x", "-C", tecos], { input: tar });
}
if (!existsSync(resolve(tecos, "node_modules"))) symlinkSync("../../node_modules", resolve(tecos, "node_modules"));
const romPath = resolve(tecos, "build/debug80/tecos.rom");
if (!existsSync(romPath)) sh(process.execPath, ["tools/build.mjs", "debug80"], { cwd: tecos });
check(romPath, PINS.tecos.rom.sha256, "TEC-OS ROM");

// The clones
for (const [key, nodeModules] of [["atom", "atom"], ["edit", "edit"]]) {
  const dir = resolve(ROOT, "upstream", key);
  if (!existsSync(dir)) {
    sh("git", ["clone", "-q", home(PINS[key].repository), dir]);
    sh("git", ["-C", dir, "checkout", "-q", "-b", "thorium", PINS[key].commit]);
    sh("git", ["-C", dir, "remote", "remove", "origin"]);
  }
  if (!existsSync(resolve(dir, "node_modules"))) {
    symlinkSync(resolve(home(PINS[key].repository), "node_modules"), resolve(dir, "node_modules"));
  }
}

// ATOM.COM, from the clone at the pinned commit (not the thorium branch tip)
const atomOut = resolve(ROOT, "build/atom");
mkdirSync(atomOut, { recursive: true });
const pinned = resolve(ROOT, "build/atom-pinned");
if (!existsSync(pinned)) {
  mkdirSync(pinned, { recursive: true });
  const tar = execFileSync("git", ["-C", resolve(ROOT, "upstream/atom"), "archive", PINS.atom.commit], { maxBuffer: 1 << 30 });
  execFileSync("tar", ["-x", "-C", pinned], { input: tar });
  symlinkSync(resolve(home(PINS.atom.repository), "node_modules"), resolve(pinned, "node_modules"));
}
const atomCli = resolve(pinned, "bin/atom.mjs");
if (!existsSync(resolve(atomOut, "ATOM.COM"))) {
  sh(process.execPath, [atomCli, "-t", "cpm22", "src/z80/cpm22.asm", resolve(atomOut, "ATOM.COM"), resolve(atomOut, "atom.lst"), resolve(atomOut, "atom.sym")], { cwd: pinned });
}
check(resolve(atomOut, "ATOM.COM"), PINS.atom.artifacts["ATOM.COM"].sha256, "ATOM.COM");

// EDIT.COM, by desktop Atom at the pinned commit from Edit's pinned source
const editOut = resolve(ROOT, "build/edit");
mkdirSync(editOut, { recursive: true });
const editSrc = resolve(ROOT, "build/edit-pinned");
if (!existsSync(editSrc)) {
  mkdirSync(editSrc, { recursive: true });
  const tar = execFileSync("git", ["-C", resolve(ROOT, "upstream/edit"), "archive", PINS.edit.commit], { maxBuffer: 1 << 30 });
  execFileSync("tar", ["-x", "-C", editSrc], { input: tar });
}
if (!existsSync(resolve(editOut, "EDIT.COM"))) {
  sh(process.execPath, [atomCli, "src/editor.asm", resolve(editOut, "EDIT.COM"), resolve(editOut, "edit.lst")], { cwd: editSrc });
}
check(resolve(editOut, "EDIT.COM"), PINS.edit.artifacts["EDIT.COM"].sha256, "EDIT.COM");

// Censuses
const { census } = await import("./census.mjs");
for (const [lst, out] of [["build/atom/atom.lst", "build/atom/census.json"], ["build/edit/edit.lst", "build/edit/census.json"]]) {
  writeFileSync(resolve(ROOT, out), JSON.stringify(census(readFileSync(resolve(ROOT, lst), "latin1")), null, 1) + "\n");
}
console.log("prepared");
