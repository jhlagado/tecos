import assert from 'node:assert/strict'

export function checkChannels({ card, boot, edit, quit, volume, sha, s }) {
  const path = '"B:SCORE.DAT"'
  const cases = [
    ['extra', [
      'PRINT "FIRST":OPEN 1,' + path + ',"W":PRINT#1,"1,2":PRINT#1,37:CLOSE 1',
      'OPEN 1,' + path + ',"R":INPUT#1,X:INPUT#1,Y:PRINT X;Y',
    ], /FIRST[\s\S]*EXTRA IGNORED[\s\S]*1\s+37/],
    ['keyboard', [
      'OPEN 1,' + path +
      ',"W":PRINT#1,"START":INPUT A$:PRINT#1,A$:PRINT "GOT ";A$',
    ], /GOT HI/],
    ['hello', ['PRINT "HELLO WORLD"'], /HELLO WORLD/],
    ['records', [
      'N%=3:F$="B:SCORE":OPEN N%,F$+".DAT",CHR$(87)',
      'FOR I%=1 TO 80:PRINT#N%,I%:NEXT:CLOSE N%',
      'OPEN 2,' + path +
      ',"r":FOR I%=1 TO 80:INPUT#2,K%:S%=S%+K%:NEXT:CLOSE 2:PRINT S%',
    ], /3240/],
    ['fields', [
      'OPEN 1,' + path + ',"W":PRINT#1,"ALPHA,12.5":CLOSE 1',
      'OPEN 1,' + path + ',"R":INPUT#1,A$,X:PRINT A$;X',
    ], /ALPHA +12[.]5/],
    ['string', ['OPEN 1,' + path + ',"R":INPUT#1,A$:PRINT A$'], /OLD/],
    ['serial', [
      'OPEN 1,"tty:":OPEN 2,' + path + ',"W"',
      'GET#1,A$,B$:PRINT LEN(A$);ASC(B$):INPUT#1,N%:PRINT N%:PRINT#1,"SERIAL":CLOSE 1',
      'PRINT#2,"Z7":CLOSE 2:OPEN 2,' + path +
      ',"R":GET#2,A$,K%:PRINT A$;K%:CLOSE 2',
    ], /1\s+26\s+317\s+Z\s+7/],
    ['recover', [
      'OPEN 1,' + path + ',"W":ON ERROR GOTO 30',
      'OPEN 1,"TTY:"',
      'PRINT ERR;ERL:PRINT#1,19:CLOSE 1:OPEN 1,' + path +
      ',"R":INPUT#1,N%:PRINT N%',
    ], /52\s+20\s+19/],
    [
      'direction',
      ['OPEN 1,' + path + ',"W":PRINT#1,"PARTIAL"', 'INPUT#1,A$'],
      /FILE I\/O ERROR IN 20/,
    ],
    [
      'rollback',
      ['OPEN 1,' + path + ',"W":PRINT#1,"PARTIAL"', 'PRINT 1/0'],
      /DIVISION BY ZERO ERROR IN 20/,
    ],
    [
      'invalid',
      ['OPEN 1,' + path + ',"R":INPUT#1,N%'],
      /FILE I\/O ERROR IN 10/,
    ],
    [
      'eof',
      ['OPEN 1,' + path + ',"R":INPUT#1,A$', 'GET#1,B$'],
      /FILE I\/O ERROR IN 20/,
    ],
    ['closed', ['PRINT#3,"BAD"'], /FILE I\/O ERROR IN 10/],
    ['commit', [
      'ON ERROR GOTO 30:OPEN 1,' + path + ',"W":PRINT#1,"DONE":PRINT "OK"',
      'END',
      'PRINT "TRAPPED"',
    ], /OK/],
  ]
  for (const [label, lines, pattern] of cases) {
    const img = card.slice(), work = volume(img, 'WORK')
    work.write(
      'TEST.BAS',
      Buffer.from(lines.map((l, i) => (i + 1) * 10 + ' ' + l).join('\r\n')),
      { text: true },
    )
    work.write('SCORE.DAT', Buffer.from('OLD'), { text: true })
    const old = sha(work.read('SCORE.DAT'))
    function start(image) {
      const p = boot(image)
      if (label === 'serial') {
        p.command('CON TTY')
        p.command('CON VDP 40')
      }
      return p
    }
    const m = start(img)
    edit(m, 'BASE B:TEST.BAS\r')
    function execute(p, editor) {
      const from = p.output.length
      p.type(editor ? '\x12' : 'B:TEST\r')
      if (label === 'serial') {
        for (const byte of [0, 26, ...Buffer.from('317\r')]) {
          p.runUntil(() => p.pc === p.sym('BREADER'), 50e6, 'serial input')
          p.tec1g.queueSerial([byte])
          p.runUntil(() => p.pc === p.sym('BRDRX'), 20e6, 'reader')
          assert.equal(p.cpu.cpu.a, byte)
        }
      }
      if (label === 'keyboard') {
        p.expect(/\? $/, { from, maxCycles: 50e6 })
        p.type((editor ? '' : '\x1b') + 'HX\x08I\r')
      }
      if (editor) p.expect(/\[Edit\]$/, { from, maxCycles: 150e6 })
      else p.expect(/A:BASIC>$/, { from, maxCycles: 150e6 })
      if (label === 'serial') assert(p.serialText().includes('SERIAL\r\n'))
      assert.match(
        p.text(from),
        pattern,
        label + ' ' + p.text(from).slice(-200),
      )
    }
    execute(m, true)
    edit(m, ' ')
    const result = sha(work.read('SCORE.DAT'))
    if (['rollback', 'direction'].includes(label)) assert.equal(result, old)
    if (label === 'commit') {
      assert.equal(
        Buffer.from(work.read('SCORE.DAT')).subarray(0, 6).toString(),
        'DONE\r\n',
      )
    }
    const mark = m.output.length
    m.type('\x02')
    m.runUntil(() => m.pc === s.EDKEY || m.ready(), 300e6, 'return')
    assert.match(m.text(mark), /COM WRITTEN/)
    edit(m, ' ')
    quit(m)
    const tools = volume(img, 'BASIC')
    for (
      const f of ['BASE.COM', 'BASEC.COM', 'BAZ.COM', 'BAZC.COM', 'BAZC.RTL']
    ) tools.erase(f)
    work.write('SCORE.DAT', Buffer.from('OLD'), { text: true })
    const native = img.slice()
    if (label === 'hello') assert.equal(work.read('TEST.COM').length, 512)
    if (label === 'keyboard') {
      const p = boot(native), from = p.output.length
      p.type('B:TEST\r')
      p.expect(/\? $/, { from, maxCycles: 50e6 })
      // Matrix code 03 alone means Up. Hold Ctrl with the physical C key.
      p.enqueueKey(38, 1)
      p.runUntil(
        () => {
          p.pumpInput()
          return p.ready()
        },
        50e6,
        'abort',
      )
      const disk = volume(native, 'WORK')
      assert.equal(sha(disk.read('SCORE.DAT')), old)
      assert(!disk.list().some((f) => f.name.includes('.~')))
    }
    if (label === 'commit') {
      const full = img.slice(), disk = volume(full, 'WORK')
      disk.write('FILL.DAT', new Uint8Array(disk.freeBytes()))
      assert.equal(disk.freeBytes(), 0)
      const out = boot(full).command('B:TEST')
      assert.match(out, /FILE I\/O ERROR/)
      assert.doesNotMatch(out, /TRAPPED/)
      const after = volume(full.slice(), 'WORK')
      assert.equal(sha(after.read('SCORE.DAT')), old)
      assert(!after.list().some((f) => f.name.includes('.~')))
      assert.deepEqual(after.verify(), [])
    }
    execute(start(native), false)
    const saved = native.slice()
    boot(saved)
    const files = volume(saved, 'WORK')
    assert.equal(sha(files.read('SCORE.DAT')), result, label)
    assert.deepEqual(files.list().map((f) => f.name).sort(), [
      'SCORE.DAT',
      'TEST.BAS',
      'TEST.COM',
    ])
    assert.deepEqual(files.verify(), [])
    console.log(label, files.read('TEST.COM').length)
  }
}
