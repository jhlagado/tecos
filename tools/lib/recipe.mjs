// Build a card from a tecos-file-recipe-v1 document. Runs in Node and in the
// browser: the caller supplies fetch(url) returning the file's bytes.

import { createContainer, descriptorAt, tableSum, headerChecksum, parseContainer, findVolume, volumePayload } from "./container.mjs";
import { CpmVolume } from "./cpmfs.mjs";
import { format } from "./format.mjs";

export async function sha256Hex(bytes) {
  const digest = await globalThis.crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

// Requests at a time: a browser holds about this many to one server.
const AT_ONCE = 6;

/** Each distinct URL of FILES fetched once, AT_ONCE at a time: its bytes and their SHA-256, by URL. */
async function fetchAll(files, fetchFile) {
  const waiting = [...new Set(files.map((f) => f.url))];
  const got = new Map();
  await Promise.all(Array.from({ length: AT_ONCE }, async () => {
    while (waiting.length) {
      const url = waiting.shift();
      try {
        const bytes = await fetchFile(url);
        got.set(url, { bytes, sha256: await sha256Hex(bytes) });
      } catch (e) {
        waiting.length = 0; // one failure fails the card: ask for no more
        throw e;
      }
    }
  }));
  return got;
}

/** Fetch, verify and place every file; return the new container image. */
export async function buildRecipe(recipe, fetchFile) {
  if (recipe.schema !== "tecos-file-recipe-v1") throw new Error(`unsupported recipe schema ${recipe.schema}`);
  const image = createContainer(recipe.volumes.map((v) => ({ ...v, readOnly: false })), { drives: recipe.drives ?? 0 });
  const info = parseContainer(image);
  const files = recipe.components.flatMap((c) => c.files);
  const got = await fetchAll(files, fetchFile);
  for (const file of files) {
    const { bytes, sha256 } = got.get(file.url);
    if (bytes.length !== file.bytes) throw new Error(`${file.name}: ${bytes.length} bytes, recipe says ${file.bytes}`);
    if (sha256 !== file.sha256) throw new Error(`${file.name}: SHA-256 mismatch`);
    const v = findVolume(info, file.drive ?? "A");
    new CpmVolume(volumePayload(image, v), v.g).write(file.name, bytes, { user: file.user ?? 0 });
  }
  // Read-only flags go on last, once the files are written.
  const header = image.subarray(0, format.blockBytes);
  recipe.volumes.forEach((v, i) => {
    if (v.readOnly) {
      image[descriptorAt(i) + format.descriptor.fields.flags.offset] |=
        format.descriptor.flags.readOnly;
    }
  });
  if (info.minor >= 1) {
    const sum = tableSum(image, recipe.volumes.length);
    header[format.header.fields.tableSum.offset] = sum & 0xff;
    header[format.header.fields.tableSum.offset + 1] = sum >> 8;
  }
  const sum = headerChecksum(header);
  header[format.header.fields.checksum.offset] = sum & 0xff;
  header[format.header.fields.checksum.offset + 1] = sum >> 8;
  parseContainer(image);
  return image;
}
