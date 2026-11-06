# Checked native control-frame component

`src/runtime/control.asm` implements the frozen GOSUB frame and RETURN storage
operations. It is now selectively linked by the native GOSUB/RETURN compiler; see
native-control.md for startup ownership and native compilation evidence.
FOR/FN compilation remains open.

`GSUBPUSH` is the native eight-character spelling of `GOSUB_PUSH`: HL is an owned
native continuation, DE is its BASIC source line, and the helper returns no
value. `RRETURN` implements RETURN's result in HL. Both use CALL/RET, preserve
IX/IY/all alternate registers and use the CPU stack only for bounded helper
work, independently of BASIC nesting depth.

The caller initializes a distinct owned TPA interval through `CTINIT` (HL base,
DE exclusive limit). The component chooses no capacity or startup reservation.
Three local words track base, limit and next allocation; context+6 is the live
frame head. A seven-byte GOSUB frame is tag1, previous u16, continuation u16 and
source-line u16, exactly as the approved ABI specifies. Capacity is the number
of complete frames that fit the supplied interval, with checked arithmetic.

Reserve the complete frame before changing frame bytes, next or head. A failed
reservation preserves existing arena/control state. RETURN validates visited
tags, full extents against the allocated end and strictly decreasing owned
links before publishing a pop. It discards FOR frames above the nearest GOSUB,
restores the saved source line and reclaims the found frame and those above it.
Empty/FOR-only chains report RETURN WITHOUT GOSUB without mutation. FN is an
explicit unsupported barrier here; it is never silently discarded without
parameter restoration. Checks do not authenticate the entire earlier chain or
promise arbitrary self-modified-state semantics.

`CTERROR` is a private terminal-format adapter taking HL line, DE prefix and B
byte count. It does not redefine the frozen public RAISE(error-id-in-A) ABI.
`RT_FAIL` terminates invalid internal state. The component driver substitutes
returning observation stubs solely to inspect failures and stack balance;
production adapters do not return.

The current native build measures378component bytes:317instructions,
6state bytes and55diagnostic-string bytes. Root tests exercise360native
operations in18fixtures; independent review adds2952operations in8fixtures.
Tests include zero/partial/exact capacity,146nested frames in a1024-byte test
arena, mixed FOR/GOSUB chains, invalid links/tags/truncated frames, unchanged
state on refusal, the actual TPA boundary, context preservation, memory watches,
register-bank preservation and CPU-stack canaries. The observed helper stack
peak is10bytes; this is a component result, not a full-runtime bound.

```sh
node tools/qualify-control-frames.mjs TECOS_ROOT PACKET_OUTPUT REPORT.json
```

The1024-byte fixture is the existing model input, not a chosen product limit.
A control-only selected runtime can derive its arena from otherwise unused
free TPA; mixing heap, evaluation and dynamic-string consumers still needs
explicit partition/lifetime design and native calibration before integration.
