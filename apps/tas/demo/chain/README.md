# Several statements on a line

[chain.asm](chain.asm) prints `LINE 1` to `LINE 5` and returns to the CCP. It is
written with chained lines, a backslash between statements, in the recommended
style: labels on their own lines, at most three statements a line, and one
comment column for the file, each line's comment saying what the line does.

```
A>TAS CHAIN
A>CHAIN
```

On the host, `node --test tools/test/chain.test.mjs` assembles it with
`dist/TAS.COM`, checks that its image is the one its statements give one to a
line, and runs it. It answers to the chained-line style, not to the compact
checker, whose 40-column layout it doesn't use.
