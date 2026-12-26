# NPL ROM website

Vite and React site for NPL ROM Sagarmatha.

```bash
cd website
npm install
npm run dev
```

Then visit `http://127.0.0.1:5173`.

Production build:

```bash
npm run build
npm run preview
```

## Update downloads

Edit `src/data/downloads.json`. Each device has a Drive folder. Add a file only after it is uploaded:

```json
{
  "name": "NPL_....zip",
  "kind": "ROM",
  "date": "2026-12-25",
  "url": "https://drive.google.com/file/d/FILE_ID/view?usp=sharing"
}
```

## Update the changelog

`src/data/changelog.json` is the first-parent NPL branch history, starting at the Sagarmatha skin `e9c1e3f0`. `src/data/release-notes.json` is the plain-language list since the last public release. Regenerate both, and any SHA-256 that can be read from a local ZIP already listed in `downloads.json`, from `website/`:

```bash
npm run site
```

The build menu can do the same with `[s] Update website`. A ROM or OTA built with `-sha` writes `<zip>.sha256` next to the ZIP. After that file is uploaded, run the site update again so the downloads page shows the hash.
