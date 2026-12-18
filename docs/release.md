# Releasing Tecos through Workbench

One path takes a Tecos commit to the public Workbench. Each step has a
check that must pass before the next begins. The commands assume a
Tecos checkout and a Workbench checkout with its `tec-os` submodule.

On a small machine run the heavy steps one at a time under a memory
guard. A full strict run of either repository takes about half an hour.

## 1. Tecos

Everything here happens before `main` moves.

1. `npm ci`, then `npm run inputs` to confirm every pinned application
   file. The TAS runner is prepared as the README describes.
2. When any card file changes, bump the starter revision in
   `tools/media.mjs`. Before that, record the outgoing revision with
   its commit: `node tools/starter-history.mjs --rebuild <commit>`,
   where the commit is the one that published it. Step 4 records the
   new revision in the history.
3. `npm run build` twice. Both runs print the same leading SHA-256
   digits. The size line gives the ROM bytes used and the reference
   TPA for a two-volume card.
4. `npm run media` writes `dist/`. It also rewrites generated
   documents and `host/starter-history.mjs`. Commit those changes.
5. `shasum -a 256 dist/tecos.rom dist/starter.img` gives the two
   hashes that every later step compares against.
6. `node tools/tecvol.mjs verify dist/starter.img` lists each volume
   without a fault.
7. Run every test file serially with `STRICT=1`, each in a fresh
   process, twice. Every test passes, none is skipped and the two runs
   agree by name and result.
8. `git status` is clean. Land the commit on `main` by fast-forward
   and push it.

Record the commit, the two full hashes, the free ROM bytes and the TPA.

## 2. Workbench pin

1. Move the `tec-os` submodule to the Tecos commit and run
   `npm run inputs -- --refresh` in it when a pinned input changed.
2. `npm run tecos` builds the ROM and media in the submodule and
   reports what differs from `pins.json`. Update `pins.json` with the
   ROM hash, the recipe's canonical digest and each file hash.
3. Commit the submodule pointer and `pins.json` together. The check
   compares the committed pointer with the submodule's checkout, so it
   cannot pass before this commit.
4. `node tools/tecos.mjs --check` passes without rebuilding.
5. `node tools/guest-profile.mjs --rebind` binds the guest profile to
   the new ROM. Commit `src/guest-profile.json` only when every changed
   byte is an address operand.
6. `npm --prefix app install`, then `npm run build` and
   `npm run quick`.
7. `npm run test:strict` under the guard. Saved-card checks must cover
   a card from before the change, with its own shell and display
   choices kept.
8. Push to Workbench `main`. A push to `main` deploys nothing. The
   site is served from `gh-pages`.

## 3. Editions

Workbench publishes three editions, each with its own card library in
the browser.

| Edition | Address | Build setting |
| --- | --- | --- |
| Main | `workbench.tec-os.org/` | none |
| Preview | `workbench.tec-os.org/preview/` | `VITE_WORKBENCH_PREVIEW=1` |
| LIVE | `workbench.tec-os.org/live/` | `VITE_WORKBENCH_LIVE=1` |

1. From a clean checkout at the pinned commit, build each edition in
   `app` with `npx vite build --outDir <dir> --emptyOutDir` and its
   setting, into three separate directories. Set only one setting for
   each build.
2. Each `build.json` names both commits, says both trees were clean
   and lists the same number of files.
3. Rebuild the starter card from each edition's files. All three give
   the `dist/starter.img` hash from section 1.
4. Stage the three directories in a worktree of `gh-pages` as the
   root, `preview/` and `live/`. Remove the earlier hashed files from
   each. Keep `CNAME`, `.nojekyll` and any other tree, such as
   `live-test/`, unchanged.

## 4. Publish

Publishing is a separate decision each time. A push to `main` in either
repository does not authorise it.

1. Push the staged commit to `gh-pages` and wait for the Pages run to
   pass.
2. Download `build.json` from each public address and compare it with
   the local build. Then download every file it lists and compare each
   hash. `build.json` does not list its own hash.
3. Rebuild the starter card from each edition's downloaded files and
   compare its hash once more.
4. In a fresh browser profile on each public address, create a starter
   card, run `DIR HELLO.*`, open `LIVE HELLO`, press E, then Esc, then
   Q and Y, and confirm the prompt returns. Allow the display to settle
   before each key. Confirm the three editions show separate libraries.
5. Open a card saved before the release and confirm it still starts
   with its own files.

## 5. Record

Record the Tecos commit, the Workbench commit, the `gh-pages` commit,
the ROM and starter hashes and what was checked. State what was not
checked, such as physical boards.

## Rolling back

Revert the `gh-pages` commit and push. Saved cards are stored in each
browser and are not changed by a release or a rollback. A card created
from a withdrawn starter keeps its files and may need the matching ROM,
so keep the earlier build available until a replacement is public.
