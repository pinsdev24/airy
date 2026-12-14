#!/usr/bin/env python3
"""Write the latest release's version, size, date and checksum into the website before it is published.

The HTML carries the values of the release that was current when it was last edited, marked with
data-release="..." (an element's text) and data-release-href="..." (a link's href). This replaces them
with the latest published release from the GitHub API, so the download buttons and the SHA-256 on the
page always match what GitHub serves. It fails, and nothing is published, if anything looks wrong.

Usage: stamp-site-release.py <site folder>
Reads GITHUB_REPOSITORY (owner/name) and, if set, GH_TOKEN from the environment.
"""
import datetime
import html
import json
import os
import re
import sys
import urllib.request
from pathlib import Path


def latest_release(repo: str, token: str) -> dict:
    headers = {"Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    request = urllib.request.Request(f"https://api.github.com/repos/{repo}/releases/latest", headers=headers)
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def release_values(repo: str, release: dict) -> tuple[dict, dict]:
    version = release["tag_name"].removeprefix("v")
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        sys.exit(f"The latest release, {release['tag_name']}, is not a plain version such as v1.2.3")
    dmgs = [asset for asset in release["assets"] if re.fullmatch(r"Airy-[0-9A-Za-z.\-]+\.dmg", asset["name"])]
    if len(dmgs) != 1:
        sys.exit(f"Expected one Airy-*.dmg in {release['tag_name']}, found {len(dmgs)}")
    dmg = dmgs[0]
    digest = dmg.get("digest") or ""
    if not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
        sys.exit(f"GitHub lists no SHA-256 for {dmg['name']}")
    prefix = f"https://github.com/{repo}/releases/"
    for url in (dmg["browser_download_url"], release["html_url"]):
        if not url.startswith(prefix):
            sys.exit(f"Unexpected release URL: {url}")
    published = datetime.datetime.fromisoformat(release["published_at"].replace("Z", "+00:00"))
    text = {
        "version": version,
        # Decimal megabytes, as Finder shows them.
        "size": f"{dmg['size'] / 1_000_000:.1f} MB",
        "date": f"{published:%B} {published.day}, {published.year}",
        "dmg": dmg["name"],
        "sha256": digest.removeprefix("sha256:"),
    }
    links = {"dmg": dmg["browser_download_url"], "notes": release["html_url"]}
    return text, links


def stamp(page: str, text: dict, links: dict) -> tuple[str, set]:
    used = set()

    def element(match: re.Match) -> str:
        key = match.group(3)
        if key not in text:
            sys.exit(f'Unknown data-release="{key}"')
        used.add(key)
        return match.group(1) + html.escape(text[key])

    # A marked element holds plain text only: <span data-release="version">0.1.0</span>
    page = re.sub(r'(<(\w+)\b[^>]*\bdata-release="([\w-]+)"[^>]*>)([^<]*)(?=</\2>)', element, page)

    def link(match: re.Match) -> str:
        tag = match.group(0)
        key = re.search(r'\bdata-release-href="([\w-]+)"', tag)
        if not key:
            return tag
        if key.group(1) not in links:
            sys.exit(f'Unknown data-release-href="{key.group(1)}"')
        used.add("href:" + key.group(1))
        return re.sub(r'(?<![\w-])href="[^"]*"', f'href="{html.escape(links[key.group(1)])}"', tag, count=1)

    page = re.sub(r"<a\b[^>]*>", link, page)

    # Structured data for search engines.
    for field, value in (("softwareVersion", text["version"]), ("fileSize", text["size"]),
                         ("downloadUrl", links["dmg"])):
        page, count = re.subn(rf'("{field}":\s*)"[^"]*"', lambda m: m.group(1) + json.dumps(value), page)
        if count:
            used.add("ld:" + field)
    return page, used


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    site = Path(sys.argv[1])
    repo = os.environ["GITHUB_REPOSITORY"]
    text, links = release_values(repo, latest_release(repo, os.environ.get("GH_TOKEN", "")))
    print(json.dumps({**text, **links}, indent=2))

    stamped = {}
    for path in sorted(site.rglob("*.html")):
        page, used = stamp(path.read_text(encoding="utf-8"), text, links)
        path.write_text(page, encoding="utf-8")
        stamped[path.relative_to(site).as_posix()] = used

    # The home page must carry every value, or a marker was lost in an edit.
    expected = set(text) | {"href:" + key for key in links} | {"ld:softwareVersion", "ld:fileSize", "ld:downloadUrl"}
    missing = expected - stamped.get("index.html", set())
    if missing:
        sys.exit(f"index.html is missing release markers: {', '.join(sorted(missing))}")
    print(f"Stamped {len(stamped)} page(s) with {text['version']}.")


if __name__ == "__main__":
    main()
