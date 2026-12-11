# Direct service loader model

This branch implements a host model of direct service loading. I am keeping
the ROM, supervisor and study pins unchanged for review. The baseline is
Tecos main `1af91b4f1c77d7bcdb25b29e9163f76d56802a8d`. Origo P3 supplies context,
including KD-496's ABI 6.7 budget. This is an isolated model increment,
not a qualified Origo stage or a main landing.

## Transfer and allocation

`tools/lib/direct-service-loader.mjs` reads the existing 25-byte v4 header
through a 128-byte scratch record. The supplied reader implements sequential
128-byte DMA reads with BDOS-like status codes. The in-memory reader adapter
requires physical records, including disk padding. The runnable comparison
pads ordinary file bytes as CP/M would store them.

For current exclusive ceiling C, image I and extra RAM X, allocation is:

```
upper = floor(C / 256) * 256
pages = ceil((I + X) / 256)
base = upper - pages * 256
```

The sum must fit a 16-bit size, the base must reach the service floor
`7A00h` and `base >= protectedEnd`. The caller supplies `protectedEnd`, the
exclusive upper bound of every live program byte, stack byte and workspace
byte. Equality fits. One byte beyond the base refuses the load before any
target write. This models a reserved stack interval, not the current SP.
The actual current ceiling is used again for each subordinate load.

Only whole records wholly inside the image use final memory as DMA. The first
record and mixed records use scratch. Only the image prefix of its final
record is copied. Dependencies and relocation bytes are consumed from scratch,
including suffixes shared with the image and metadata spanning records. They
never occupy extra RAM, page waste or the preceding service. Relocation adds
the final page to marked high bytes in place. Gap 255 advances without
patching. Gap zero retains the ROM's v4 behaviour, including a first zero
patching header byte 24. The packer never emits that first zero.

The model checks INIT, REMOVE and recognised execution-entry offsets, stack
allowances, restart claims and dependency versions. Dependencies resolve
against supplied record descriptions. Successful loads subtract the existing
three stack allowances and write the ROM's pre-INIT resident header. Extra
RAM and page waste remain untouched, as in the existing loader. Content
after the declared relocation list is ignored, including service overlays.

Publication is a host owner-list operation after validation and relocation.
A failure leaves that list, ceiling and resource allowances unchanged. The
uncommitted image interval may contain partial reads or relocation writes.
The next load overwrites its image there. Unload releases only the newest
removable allocation and restores its exact prior ceiling, stack allowances
and model restart ownership. Neither failure nor unload erases free memory.

## Running and evidence

With the project's normal dependencies and pinned build inputs prepared:

```sh
npm run test:direct-service
npm run build
npm run model:direct-service
node tools/direct-service-loader.mjs /path/to/TEA.SVC /path/to/TBUG.SVC
```

The default run compares a generated service with the unchanged ROM loader
and demonstrates two compatible services with reverse unload. Optional file
arguments add individual comparisons. Exactly two supplied files also exercise
their combined allocation rejection. The comparison executes `SVCLOAD` in a
flat Z80 harness and stops at its first `SVCCALL`, before INIT. It compares
every resident image byte with the host model. This does not boot a machine
or execute a service callback.

The unchanged distribution files were fetched into disposable `build/` inputs
from the remote main revisions below on 12 December 2026. No source checkout,
build or pin in either project was changed.

| Input | Repository and main revision | File SHA-256 |
| --- | --- | --- |
| TEA | `jhlagado/tea` `f1159a82887c3ca7bb482f3d026bc3562e2a40f7` | `82b49a09359ecd1c824d9fed0a053d5b3b6ca14ebfdb2b2d23a890af60a5dd36` |
| TBUG | `jhlagado/tbug` `661083cfb09265b5b2abfd852f384b5ca72d08c3` | `73067db12efb78183d99a6ed89a7da0562f4975883612d0e1ec0c59053bc7862` |

For example, fetch each file with `gh api` using
`repos/jhlagado/tea/contents/dist/TEA.SVC?ref=<revision>`, select `.content`
and base64-decode it. Quote the API argument in shells that expand `?`.
The full numeric comparison and resident hashes are in
[direct-service-loader-evidence.json](direct-service-loader-evidence.json).

The run uses the built two-volume reference ceiling `B8F5h` and a protected
bound of `8100h`. The three-drive starter card has a different ceiling.

| Individual input | Image | Extra | Occupied pages / bytes | Page waste | Ceiling slack | Remaining TPA | Free above protected bound |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| TEA | 12,470 | 0 | 49 / 12,544 | 74 | 245 | 34,304 | 1,536 |
| TBUG | 9,866 | 0 | 39 / 9,984 | 118 | 245 | 36,864 | 4,096 |

Scratch workspace is 128 bytes separately for either load. Host objects,
owner-list entries, counters and control state have no measured target layout.
The protected bound must include scratch if a later target implementation
places it in the live TPA. No target code or supervisor size is claimed.
The first allocation also consumes the 245 bytes above the last whole page.
Remaining TPA counts `0100h` to the new base, including existing live contents.
It is not a promise that all those bytes are free. Smaller files or smaller
relocation lists do not release resident pages. A smaller image releases space
only when `image + extra` crosses a page boundary.

TEA and TBUG match executed ROM resident bytes individually. Their combined
88 pages exceed the 62 whole pages between `7A00h` and `B800h`, so they do not
fit together even with no live program. The existing staged path puts 14,208
and 11,136 bytes respectively into the protected TPA starting at `0100h`.
The direct model preserves all bytes outside its candidate image.

Focused tests cover compatible LIFO loads, nonaligned ceilings, exact fit and
one-byte overlap, extra RAM, dependencies crossing records, gap 255 and zero,
bad headers and entries, stack and restart limits, damaged relocation,
missing and old dependencies, truncation at each record, a short physical
record and an injected read error after relocation has begun. Recovery loads
and reverse unloads retain the previous owner and protected contents.

Validation on this branch: the 10 focused host tests pass, the existing 110
service tests pass and the unchanged ROM builds with the hash recorded in the
evidence. The default comparison and the individual remote-file comparisons
pass. The full strict suite has not been run for this isolated increment.

## Compatibility and later merge criteria

There is no new service format or producer requirement. As with v4 today,
padding can conceal a logical truncation inside a physical record and a
structurally valid bit change cannot be detected without a checksum. A reader
must confine even a failed DMA write to its supplied 128-byte destination.
Nonlocal BDOS aborts and external side effects are not modelled as read statuses.

Before merging this model later, I need an independent read-only review of
the transfer bounds, v4 byte comparison and failure tests. The branch remains
off main. P3's two strict passes at the same final clean head still apply to
a main landing. This increment does not claim that qualification.

Before implementing a target loader or supervisor, the required evidence is:

- A measured target workspace, code and stack budget, including scratch,
  FCB/DMA preservation, saved registers, return frames and interrupts. The
  unchanged ROM build uses 15,770 bytes with 614 free. A one-page supervisor
  remains an aspiration.
- Executed record I/O at the final destination with guard regions, injected
  disk errors and nonlocal aborts, on the real memory and banking paths.
- INIT/REMOVE failure recovery, retained hooks, registry validation and
  dependencies supplied by earlier residents, including restart-vector cleanup.
- A live application and its stack surviving two subordinate loads and reverse
  unload through a public supervisor operation. The current CCP stages services
  and assumes unload happens with no running program. SHELL.SVC uses TPA stack
  and overlay storage. Its existing semantics need an explicit integration plan.
- Defined command-processor ownership, service execution entry and nested
  command behaviour, warm boot during load and removal, cancellation and the
  lifetime of cached service pointers. Host owner release proves none of these.
