# Managed service lifecycle proposal

I want to keep COM programs and relocatable services as distinct executable
forms. Services can remain resident between invocations, but returning control
and releasing their memory are separate operations. The coordinator decides
what runs next and when an eligible service is unloaded.

The [handoff demo](supervisor.md#managed-handoff-demo) implements the first
managed return with two small services. The wider tool contract below remains
a proposal for the editor and debugger.

## Memory and stacks

The Z80 has one active SP. Tecos reserves separate stacks for its own bounded
operations: BDOS 64 bytes, BIOS 48, command processor 56 and housekeeping 56.
These are OS resources. They are not a general application stack allocation.

A COM or service execution entry starts with the command processor's stack
and a warm-boot return word, leaving 54 bytes below that word. An application
can establish its own stack in memory it owns. A service entry can do the
same. The service format's three stack-use fields declare additional use of
the OS stacks, rather than allocating a private stack.

| Component | Current working stack | Ownership consequence |
| --- | --- | --- |
| TEA | 128 bytes in its 6,740-byte external workspace below the resident image | The stack and the rest of that workspace must fit above the protected live target |
| TEAX | The same StackTop/StackLow arrangement, with export work aliased into TEA's work area | Its invocation also needs an external workspace reservation |
| TBUG | 64-byte command stack within its resident image | It separately saves and restores the debugged program's SP |
| A COM caller | The small initial stack or its own reserved stack | Its saved frames must survive every subordinate invocation |

I will retain separate working stacks and add a global memory and lifetime
view in the coordinator. For each component that view needs its image and
declared extra bytes, any external workspace, private stack range, caller-stack
requirement and return behaviour. An executable changing SP does not itself
reserve the memory to which SP points.

The loader currently protects the explicit live-image/stack/workspace bound
and the captured caller return frame. It cannot discover an undeclared
application heap or future stack growth. The caller and coordinator must
establish those reservations before loading another image. A private stack
that overlaps the proposed service allocation is a placement refusal, not
something the loader can move automatically.

## Control and lifetime

The managed direction is:

```text
caller -> coordinator -> tool -> coordinator -> caller or next tool
```

For the first managed workflow, Q returns control to the coordinator. The
coordinator then unloads the departing service from a surviving coordinator
or caller stack and decides the next transfer. A refusal to remove keeps
the allocation owned and reports the failure. Standalone quit paths remain
unchanged. RED and BLUE exercise this policy. TEA and TBUG still use their original
entry and exit paths.

The coordinator must regain control on a surviving stack before freeing a
departing tool's pages. No saved PC or return frame may still require the
released code, stack or workspace. Data needed for the next operation must
already belong to the caller or coordinator, or have been saved to a file.

| Operation | Meaning |
| --- | --- |
| Load | Existing v4 validation, relocation, INIT and registry publication |
| Invoke | Enter a qualified tool with explicit memory and caller-state ownership |
| Complete | Return a defined result and any requested next action to the coordinator |
| Retain | Leave the inactive tool resident for another invocation |
| Unload | Call REMOVE for the eligible top allocation, releasing it only on success |

A completed invocation does not imply an unload. In particular, TBUG's
current normal exit leaves it resident. That remains the standalone baseline.
The coordinator can subsequently request an explicit LIFO pop. If REMOVE
refuses, or failed initialisation retained pages, it must account for the
actual allocation instead of treating the space as free.

## Managed and standalone entry

I propose retaining the existing execution record and command entry, then
adding a versioned managed entry where needed. Standalone commands keep their
current behaviour. A managed entry returns to the coordinator through its
agreed call context, after restoring the saved caller SP and finishing any
temporary vector or callback ownership.

The managed result must distinguish completion or quit, failure and a request
to run a target or switch tools. The final result codes and binary context
layout need agreement across the components before implementation. An
unannounced jump to another executable would bypass that decision.

The current tool paths show why one return convention cannot be assumed:

- TEA saves the incoming SP, switches to its own stack and restores the saved
  SP on Ctrl+Q. Opening a project writes that project's origin. A managed
  invocation must agree which region is editable and which live image is
  protected. Its run action needs an explicit transfer decision.
- TEAX similarly restores its saved caller SP, but currently requests removal
  at the warm boot made by its return. Managed completion must be specified
  separately from this standalone transient-service behaviour.
- TBUG's confirmed Q restores its vectors and performs normal OS warm boot.
  A named COM launch uses BDOS 47 command chaining. A managed wrapper needs a
  coordinator return path and an explicit target-state contract. A `/S`
  resident-entry test does not prove attachment to arbitrary suspended CPU
  registers and stack frames.
- TED remains a COM program. Starting it at 0100h takes ownership of that
  region. Keeping another live image there requires an explicit replacement,
  save/restore or future component split. It cannot be inferred from service
  loading support.

I prefer an explicit managed return over intercepting ordinary warm boot.
Unexpected warm boot must have a defined abort/recovery outcome. It cannot
silently resume a caller whose borrowed command-processor stack has been
reinitialised. Existing flush, recovery and standalone command paths stay
part of the OS contract.

The managed caller-state agreement must cover registers, interrupt state,
classic-bank mapping, page-zero inputs, DMA, current drive and user area. A
normal register call convention does not promise a complete process snapshot.
For example, copying 005Ch through 00FFh alone costs 164 caller-owned bytes,
before other context fields or private stack reserve. Those costs must be
measured separately from service pages and the existing 55-byte SUPV context.

## Tool switching and release coordination

TEA, TEAX and TBUG need sequential lifetimes at their current sizes. TEA uses
44 pages, TEAX 46 and TBUG 39. TEA's 6,740 external workspace bytes remain a
separate cost. A switch must finish or save the current tool's work, return
to the coordinator, remove eligible children in reverse order and then load
the next tool. Smaller image size alone does not establish more target space.

For starter-card planning, P3 owns Tecos media and release qualification,
P12 owns TEA and TEAX and P10 adopts a qualified card for Workbench later.
The proposed card includes TEA and TEAX without autoloading them. TEAX needs
separate qualification and a compatible TBG v3 TAS/TBUG set. The ROM build's
assembler input must remain independent of that application-input decision.
Pins, merges, release and deployment remain on hold.

Before implementing the shared interface I need an entry/exit and memory
matrix for the current remote revisions, executed return-path evidence and
agreement on the smallest managed context. Each tool change then needs its
own backward-compatibility tests alongside end-to-end coordinator tests.
