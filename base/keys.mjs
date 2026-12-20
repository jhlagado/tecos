// The matrix sends End as Fn-Right, a chord with no single-byte code.
export function pressEnd(m, s) {
  m.enqueueKey(6, 2)
  m.runUntil(() => {
    m.pumpInput()
    if (m.pending.length || m.pc !== s.EDKEY) return false
    const sp = m.cpu.cpu.sp
    return m.read(sp) + 256 * m.read(sp + 1) === s.EDWAIT + 3
  }, 20e6, 'End')
}
