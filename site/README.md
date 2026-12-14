# Airy website

The landing page at <https://pinsdev24.github.io/airy/>. Plain HTML, CSS and a little JavaScript: no build step, no framework, no third-party requests.

| Path | What it is |
| --- | --- |
| `index.html` | The page. |
| `404.html` | Shown by GitHub Pages for any missing path, so its links start at `/airy/`. |
| `assets/css/site.css` | All styles. Colours follow `Airy/Design/Theme.swift`; light and dark follow the visitor's Mac. |
| `assets/js/site.js` | The hero's scroll motion, the Smart Scan story, copy buttons and fade-ins. The page works without it (`noscript.css` lays the story out flat). Everything that moves respects Reduce Motion. |
| `assets/fonts` | Nunito, the wordmark's typeface, self-hosted (SIL Open Font License, see `OFL.txt`). |
| `assets/img/shots` | Screenshots of Airy with sample data, `NAME.webp` at 1x and `NAME@2x.webp` for Retina. |
| `assets/img/scenery` | The cloud layers of the sky scenes, light and dark, drawn by `scripts/clouds.html`. |

## Preview

```sh
python3 -m http.server -d site 8000
```

Then open <http://localhost:8000>.

## Publishing

`.github/workflows/pages.yml` publishes `site/` when it changes on `main`, and again whenever a release is published. Before publishing, `.github/scripts/stamp-site-release.py` writes the latest release into the page: every element marked `data-release="version|size|date|dmg|sha256"` and every link marked `data-release-href="dmg|notes"`, plus the structured data. So the download buttons and the SHA-256 shown on the page always match the release on GitHub, and nothing here needs editing for a new version. If a release is ever published by a workflow rather than by hand, run the Website workflow manually afterwards.

## Rules for changes

- **Only true claims.** Every statement about Airy must hold for the current release. No testimonials, ratings or download counts.
- **Content Security Policy.** The page allows only its own files: no inline `<script>`, no `style="…"` attributes, no external fonts, scripts or analytics.
- **Screenshots come from Airy itself.** Build a debug copy and run it with `AIRY_SNAPSHOTS`; it fills itself with sample data (sample apps included, never the ones installed on your Mac), saves every screen and quits. On a Retina screen the pictures come out at 2x:

  ```sh
  make build
  AIRY_SNAPSHOTS="$HOME/Desktop/airy-shots" build/Build/Products/Debug/Airy.app/Contents/MacOS/Airy
  ```

  Convert the ones the page uses to WebP (`cwebp -q 90`, from `brew install webp`), at full size for `NAME@2x.webp` and half size for `NAME.webp`.
- **Scenery is drawn, not downloaded.** The clouds in `assets/img/scenery` come from `scripts/clouds.html`, which says how to redraw them. There are no stock photos or third-party images on the page.
- **Screenshot data stays made-up.** Screenshot mode uses sample apps and file names; real products appear only when they are Apple's own or a developer tool Airy cleans for (Xcode, Homebrew, npm, pip).
