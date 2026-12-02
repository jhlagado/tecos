// The header is shared by the ROM loader, the service packer and the web host.
export const FORMAT = 4;
export const DHLEN = 25;

/** The execution record starts just after the header with "EX" and version 1. */
export function hasExecRecord(bytes) {
  return bytes[DHLEN] === 0x45 && bytes[DHLEN + 1] === 0x58 && bytes[DHLEN + 2] === 1;
}

/** State bit 1 requests execution when the service is installed. */
export function entersOnInstall(bytes) {
  const state = DHLEN + 3;
  return bytes.length > state && hasExecRecord(bytes) && (bytes[state] & 2) !== 0;
}
