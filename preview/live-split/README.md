# Split LIVE for the Preview card

These are the LIVE files on the Preview starter card. They come from the
split candidate in tecos-live, branch original-72 at 4b55452, a patch
build that has not landed on tecos-live main. test/inputs.json pins each
file here by its SHA-256, so a fresh checkout builds the same card.

| Card name | Built file |
| --- | --- |
| LIVE.SVC | build/split/build/rich/module/LIVE.SVC |
| LIVEDBG.SVC | build/split/build/rich/module/LIVEINS.SVC |
| LIVEED.SVC | build/split/build/rich/module/linked.svc |
| LIVEOV1.SVC to LIVEOV4.SVC | build/split/build/rich/module/ |
| LIVEDSK.SVC | build/split/route/build/LIVEDSK.SVC, the routing Disk |
| LIVESAV.SVC | build/split/sav/build/LIVESAV.SVC |
| LIVE.HLP | build/split/build/rich/module/LIVE.HLP |

LIVE.HLP replaces LIVEDBG.HLP. LIVEX.COM, HELLO.COM and HELLO.TBG keep
their earlier pins. LIVE opens a project by its name alone, so `LIVE
HELLO` opens the example and `LIVE MARK` creates a project. An argument
with an extension, such as `HELLO.ENV`, prints the usage text.

## Build

The build follows test/original-72/README.md in tecos-live, under "Stem-only
route option" and "View keys option". It runs in a detached checkout of
tecos-live at 4b55452 with Node 24 and these inputs, all absolute paths.

- TECOS_ROOT: this repository at 8db25d7, whose ABI 6.9 adds TN_FRESH to
  the 6.8 the candidate was checked against.
- TAS_ROOT: TAS f3c4001.
- LIVE_MAIN: tecos-live main at ba2e3ba.
- BASE: tecos-live editor-step at 3a9ffb4 with its prepared fixtures.

```sh
export WIDE=1 RICH=1 BUSY=1 RUNS=4 SPLIT_FCB=1 SHORT_DS=1 PASS_POINTS=1
export FOLD_BPMAP=1 REUSE_REF=1 FILE_VICTIM=1 ONE_WALK=1 SINGLE_MAP=1
export SHIFT_CK=1 BIND_EMPTY=1 DRAFT=1 QUEUE_HELP=1 SAV_RECOVER=1
export PROGRESS=1 SYM2=1 NO_ENV=1 VIEW_KEYS=1 GENERAL_SAVE=1
export DISK_ROOT="$PWD/build/split/route"
node test/original-72/build.mjs
GENERAL_SAVE= node test/original-72/disk-build.mjs
node test/original-72/sav-build.mjs
GENERAL_SAVE=1 node test/original-72/disk-build.mjs
```

Copy the files in the table into this directory under their card names,
then record each one's size and SHA-256 in test/inputs.json.
