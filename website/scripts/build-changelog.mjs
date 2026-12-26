#!/usr/bin/env node
/** Write src/data/changelog.json from the NPL branch history. */

import { execFileSync } from "node:child_process";
import { writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const OUT = resolve(ROOT, "website/src/data/changelog.json");
const SKIN = "e9c1e3f0";
const ONE_UI_9 = "d859c51e";

function git(...args) {
  return execFileSync("git", args, { cwd: ROOT, encoding: "utf8" }).trim();
}

const raw = git(
  "log",
  "--first-parent",
  "--format=%H\t%h\t%ad\t%s",
  "--date=short",
  `${SKIN}^..HEAD`,
);

const commits = [];
// git log is newest first. The current line runs from HEAD back through
// the One UI 9 config commit. Older NPL branch commits stay on 3.1.0.
let stillOneUi9 = true;
let foundOneUi9 = false;

for (const line of raw.split("\n")) {
  const [full, short, date, subject] = line.split("\t");
  const isStart = short === ONE_UI_9 || full.startsWith(ONE_UI_9);
  commits.push({
    hash: short,
    full,
    date,
    subject,
    version: stillOneUi9 ? "1.0-stable-3.2.0" : "3.1.0",
  });
  if (isStart) {
    foundOneUi9 = true;
    stillOneUi9 = false;
  }
}

if (!foundOneUi9) {
  throw new Error(`One UI 9 start commit ${ONE_UI_9} was not in the NPL branch history`);
}

const oneUi9Count = commits.filter((commit) => commit.version === "1.0-stable-3.2.0").length;
const payload = {
  generatedFrom: git("rev-parse", "--short", "HEAD"),
  skin: SKIN,
  note: "NPL has no release tags. This is the first-parent history of the NPL branch, starting at the Sagarmatha skin.",
  versions: [
    {
      id: "1.0-stable-3.2.0",
      name: "1.0-STABLE",
      codename: "Sagarmatha",
      base: "3.2.0",
      platform: "One UI 9 / Android 17",
      started: "2026-09-29",
      commits: oneUi9Count,
      summary: "One UI 9 port for Galaxy S23, S23+, and S23 Ultra. This is the current Sagarmatha line.",
    },
    {
      id: "3.1.0",
      name: "3.1.0",
      codename: "Sagarmatha",
      base: "3.1.0",
      platform: "One UI 8.5 / Android 16",
      started: "2026-08-17",
      commits: commits.length - oneUi9Count,
      summary: "First NPL skin on the UN1CA engine, with Nepal wallpapers, NPL Settings, and the S23 family targets.",
    },
  ],
  commits,
};

writeFileSync(OUT, `${JSON.stringify(payload, null, 2)}\n`);
console.log(`wrote ${commits.length} commits to website/src/data/changelog.json`);
