# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

People with a Galaxy S23, S23+, or S23 Ultra who want the NPL ROM build, the matching download, and the install notes before they flash. Recorded from the existing site and the maintainer's request for a download and marketing site. Not reconfirmed in a separate interview.

## Product Purpose

Present NPL ROM, give the real download links, list the features that are in this tree, and publish the NPL branch changelog. Success is a visitor finding the right phone's file and reading the install warning before flashing.

## Positioning

NPL ROM is the Sagarmatha One UI build maintained by Cosine and Nitesh for the three S23 phones, with Nepal wallpapers and NPL Settings. The site shows those facts and the public Drive files. It does not invent release claims.

## Operating Context

Visitors open the site, check the model, download from the shared Google Drive folder, and read install notes. The Settings updater opens the same Drive folder. First install wipes the phone. An OTA package is not a first-install package.

## Capabilities and Constraints

- Devices: dm1q SM-S911B, dm2q SM-S916B, dm3q SM-S918B.
- Current line: NPL ROM 1.0-STABLE, codename Sagarmatha, base 3.2.0, One UI 9.
- Public file checked 2026-12-25: dm1q OTA dated 2026-12-22. S23+ and S23 Ultra folders are published and empty until a ZIP is uploaded.
- Changelog is the first-parent NPL branch history. The repository has no release tags.
- Call screening in this tree is Ultra-only.
- User-visible name is NPL ROM.
- Stack in use: Vite and React. Chosen earlier by the maintainer.

## Brand Commitments

- Name: NPL ROM. Codename: Sagarmatha.
- Maintainers: Cosine and Nitesh.
- Nepal photographs already used by the wallpaper module, with credits on the gallery.
- The maintainer asked for a Nepal theme, then asked to improve the site toward the 3D image scroll and theme of https://github.com/alrigroup/carbon-un1ca.web. Carbon branding, claims, and screenshots are not NPL content.

## Evidence on Hand

- `src/data/downloads.json`, `src/data/changelog.json`, `src/data/features.js`, `src/data/gallery.js`
- Wallpaper images in `public/assets/img/`
- No phone screenshots of the running ROM are in the site assets. Phone frames are composed previews: NPL ROM branding drawn over wallpaper photos, and labeled as previews.

## Product Principles

- Show only files, features, and history that the data files support.
- Keep the model match and the wipe warning next to the download action.
- Credit every photograph.
- Do not borrow another ROM's claims.

## Accessibility & Inclusion

No separate standard was stated. The site keeps keyboard focus, readable contrast, and a reduced-motion path.
