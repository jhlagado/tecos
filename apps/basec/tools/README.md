# BASEC tools

Run `npm run build` after [preparing TAS](../docs/guide.md#build-and-test).
`build.mjs` assembles the baseline editor, `build-rtl.mjs` packages the
runtime, `compiler.mjs` builds the compiler with the modules in
`channels.mjs` and `watch.mjs`, and `token-build.mjs` builds BASE.COM.
`caverns-text.mjs` checks the CAVERNS listing.

`node tools/prepare.mjs` rebuilds the generated runtime templates and binding
manifests after a change to their sources. It takes about 80 seconds.
