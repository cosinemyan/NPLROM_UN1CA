#!/usr/bin/env node
/** Refresh changelog, release notes, and download hashes from this checkout. */

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { createReadStream, existsSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const WEBSITE = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const ROOT = resolve(WEBSITE, "..");
const DOWNLOADS = resolve(WEBSITE, "src/data/downloads.json");
const NOTES = resolve(WEBSITE, "src/data/release-notes.json");

function run(command, args) {
  execFileSync(command, args, { cwd: ROOT, stdio: "inherit" });
}

function hashFile(path) {
  return new Promise((resolveHash, reject) => {
    const hash = createHash("sha256");
    const stream = createReadStream(path);
    stream.on("data", (chunk) => hash.update(chunk));
    stream.on("error", reject);
    stream.on("end", () => resolveHash(hash.digest("hex")));
  });
}

run("node", [resolve(WEBSITE, "scripts/build-changelog.mjs")]);
run("python3", [
  resolve(ROOT, "scripts/changelog.py"),
  "--json",
  NOTES,
  "--output",
  resolve(ROOT, "out/changelog/site-release-notes.txt"),
]);

const downloads = JSON.parse(readFileSync(DOWNLOADS, "utf8"));
let hashed = 0;

for (const device of downloads.devices) {
  for (const file of device.files) {
    const sidecar = resolve(ROOT, "out", `${file.name}.sha256`);
    const zip = resolve(ROOT, "out", file.name);
    if (existsSync(sidecar)) {
      file.sha256 = readFileSync(sidecar, "utf8").trim().split(/\s+/)[0];
      hashed += 1;
    } else if (existsSync(zip)) {
      file.sha256 = await hashFile(zip);
      hashed += 1;
    }
    delete file.sha256From;
  }
}

writeFileSync(DOWNLOADS, `${JSON.stringify(downloads, null, 2)}\n`);
console.log(`updated downloads.json with ${hashed} SHA-256 value(s)`);
