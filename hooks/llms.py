"""Generate agent-friendly Markdown outputs during the MkDocs build.

The hook writes a raw Markdown copy for every documentation page (served at the
page's source path, such as /HotEdge/user/gestures.md) and concatenates all
pages into llms-full.txt. Links in llms-full.txt are rewritten to canonical
absolute URLs so the single-file documentation is self-contained.
"""

from __future__ import annotations

import posixpath
import re
from pathlib import Path
from typing import Any
from urllib.parse import urljoin

_pages: list[dict[str, str]] = []
_nav_order: list[str] = []

_LINK_RE = re.compile(r"(!?\[[^\]]*\]\()([^)\s]+)((?:\s+\"[^\"]*\")?)(\))")


def on_pre_build(*, config: Any) -> None:
    _pages.clear()
    _nav_order.clear()


def on_nav(nav: Any, *, config: Any, files: Any) -> None:
    _nav_order[:] = [page.file.src_uri for page in nav.pages]


def on_post_page(output: str, *, page: Any, config: Any) -> str:
    _pages.append(
        {
            "src_uri": page.file.src_uri,
            "canonical_url": page.canonical_url or "",
            "markdown": page.markdown or "",
        }
    )
    return output


def _rewrite_links(
    markdown: str,
    src_uri: str,
    site_url: str,
    pages_by_src: dict[str, dict[str, str]],
) -> str:
    base_dir = posixpath.dirname(src_uri)
    base_url = urljoin(site_url, f"{base_dir}/" if base_dir else "")
    page = pages_by_src.get(src_uri, {})
    page_url = page.get("canonical_url") or f"{site_url}{src_uri}"

    def replace(match: re.Match[str]) -> str:
        prefix, target, title, suffix = match.groups()
        if target.startswith(("http://", "https://", "mailto:", "tel:", "data:", "//")):
            return match.group(0)
        if target.startswith("#"):
            return f"{prefix}{page_url}{target}{title}{suffix}"

        path, _, fragment = target.partition("#")
        if path.startswith("/"):
            resolved = posixpath.normpath(path.lstrip("/"))
        else:
            resolved = posixpath.normpath(posixpath.join(base_dir, path))

        linked = pages_by_src.get(resolved)
        if linked:
            url = linked["canonical_url"] or f"{site_url}{resolved}"
            if fragment:
                url = f"{url}#{fragment}"
        else:
            url = urljoin(base_url, target)
        return f"{prefix}{url}{title}{suffix}"

    return _LINK_RE.sub(replace, markdown)


def on_post_build(*, config: Any) -> None:
    site_dir = Path(config.site_dir)
    site_url = config.site_url or ""
    if site_url and not site_url.endswith("/"):
        site_url += "/"

    pages_by_src = {page["src_uri"]: page for page in _pages}
    ordered = [pages_by_src[src] for src in _nav_order if src in pages_by_src]
    seen = {page["src_uri"] for page in ordered}
    ordered.extend(page for page in _pages if page["src_uri"] not in seen)

    for page in ordered:
        dest = site_dir / page["src_uri"]
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(page["markdown"].rstrip() + "\n", encoding="utf-8")

    parts = [
        "# HotEdge — Full Documentation",
        "",
        "> Complete Markdown documentation for HotEdge, a free, local-only macOS menu bar app",
        "> that controls volume, brightness, media, seeking and apps with MacBook trackpad edge gestures.",
        "",
        f"Canonical site: {site_url}",
        "Source: https://github.com/aakku106/HotEdge",
        "",
    ]
    for page in ordered:
        canonical = page["canonical_url"] or f"{site_url}{page['src_uri']}"
        markdown = _rewrite_links(page["markdown"], page["src_uri"], site_url, pages_by_src)
        parts.extend(
            [
                "---",
                "",
                f"Source page: {canonical}",
                "",
                markdown.rstrip(),
                "",
            ]
        )

    (site_dir / "llms-full.txt").write_text(
        "\n".join(parts).rstrip() + "\n", encoding="utf-8"
    )
