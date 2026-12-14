#!/usr/bin/env python3
"""Create one Aerospike release topic in Discourse category 152.

A catalog key (products.py) selects the title and the body link. Those phrases
come from the release procedure and are not always the same. An unknown product
keeps the generic shape:

Title: Aerospike <Product> <version> (Month D, YYYY)
Body:  [Aerospike <Product> version <version>](release-notes-url) was released on Month D, YYYY.

The day is not zero-padded, and there is no comma after the month.
"""

from __future__ import annotations

import calendar
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.parse
from datetime import datetime
from typing import NoReturn, Optional

from products import lookup_product

USER_AGENT = "aerospike-discourse-release-announce"
DEFAULT_BASE_URL = "https://discuss.aerospike.com"
DEFAULT_CATEGORY_ID = 152
RELEASES_CATEGORY_SLUG = "releases-server-client"
TITLE_MAX = 255
FORBIDDEN = set('\r\n\t[]"<>#')


class RequestError(Exception):
    pass


def fail(message: str) -> NoReturn:
    print(f"::error::{message}", file=sys.stderr)
    raise SystemExit(1)


def parse_bool(value: str) -> bool:
    normalized = value.strip().lower()
    if normalized in ("1", "true", "yes"):
        return True
    if normalized in ("0", "false", "no", ""):
        return False
    fail(f"Expected true or false, got {value!r}")
    return False


def clean_text(label: str, value: str, *, allow_empty: bool = False) -> str:
    text = value.strip()
    if not text and not allow_empty:
        fail(f"{label} is empty")
    bad = sorted({ch for ch in text if ch in FORBIDDEN})
    if bad:
        shown = ", ".join(repr(ch) for ch in bad)
        fail(f"{label} contains characters that would break the Discourse title or link: {shown}")
    return text


def format_date(value: str) -> str:
    try:
        parsed = datetime.strptime(value.strip(), "%Y-%m-%d")
    except ValueError:
        fail(f"Release date must be YYYY-MM-DD, got {value!r}")
    return f"{calendar.month_name[parsed.month]} {parsed.day}, {parsed.year}"


def require_https(url: str) -> str:
    text = url.strip()
    parsed = urllib.parse.urlparse(text)
    if parsed.scheme != "https" or not parsed.netloc:
        fail(f"Release notes URL must be an https URL, got {text!r}")
    if any(ch in text for ch in " \r\n\t<>()"):
        fail("Release notes URL contains whitespace, angle brackets, or parentheses")
    return text


def header_safe(label: str, value: str) -> str:
    if any(ch in value for ch in "\r\n"):
        fail(f"{label} contains a newline")
    return value


def split_list(value: str) -> list[str]:
    return [part for part in re.split(r"[\s,]+", value.strip()) if part]


def version_sort_key(version: str) -> tuple:
    raw = version[1:] if len(version) > 1 and version[0] in "vV" else version
    key = []
    for piece in re.split(r"[.\-]", raw):
        if piece.isdigit():
            key.append((0, int(piece)))
        else:
            key.append((1, piece.lower()))
    return tuple(key)


def hotfix_train(version: str) -> str:
    if "." not in version:
        return f"{version}.X"
    head, _separator, _last = version.rpartition(".")
    return f"{head}.X"


def hotfix_paragraph(version: str, url: str, formatted_date: str) -> str:
    train = hotfix_train(version)
    return (
        f"[Aerospike Database {version}]({url}) was released on {formatted_date}. "
        "This minor release contains bug fixes. "
        f"This release is recommended for any cluster running a {train} version."
    )


def build_message(
    product: str,
    version: str,
    formatted_date: str,
    url: str,
    link_text: str,
    title_override: str,
) -> tuple[str, str, Optional[dict]]:
    spec = lookup_product(product)
    urls = [require_https(part) for part in split_list(url)]
    if not urls:
        fail("Release notes URL is empty")

    if spec and spec["kind"] == "hotfix":
        versions = [clean_text("Version", part) for part in split_list(version)]
        if len(versions) != len(urls):
            fail(
                "A database hotfix needs one release-notes URL per version "
                f"({len(versions)} versions, {len(urls)} URLs). "
                "List them in the same order. The script sorts them."
            )
        if link_text:
            print("::notice::link-text is ignored for a database hotfix post.", file=sys.stderr)
        pairs = sorted(zip(versions, urls), key=lambda item: version_sort_key(item[0]))
        ascending = ", ".join(ver for ver, _link in pairs)
        title = title_override or spec["title"].format(versions=ascending, version=ascending, date=formatted_date)
        raw = "\n\n".join(hotfix_paragraph(ver, link, formatted_date) for ver, link in reversed(pairs))
    else:
        if len(urls) != 1:
            fail("This product takes one release-notes URL")
        one = urls[0]
        if spec:
            print(f"Catalog key: {spec['key']}", file=sys.stderr)
            title = title_override or spec["title"].format(version=version, date=formatted_date)
            label = link_text or spec["link"].format(version=version)
            verb = spec["verb"]
        else:
            print(
                f"::notice::'{product}' is not a catalog key. Using the generic title and body.",
                file=sys.stderr,
            )
            title = title_override or f"Aerospike {product} {version} ({formatted_date})"
            label = link_text or f"Aerospike {product} version {version}"
            verb = "was"
        raw = f"[{label}]({one}) {verb} released on {formatted_date}."

    if len(title) > TITLE_MAX:
        fail(f"Title is {len(title)} characters; Discourse allows {TITLE_MAX}")
    return title, raw, spec


def external_id_for(category_id: int, title: str) -> str:
    digest = hashlib.sha256(f"{category_id}\n{title}".encode()).hexdigest()[:32]
    return f"asrel-{digest}"


def github_output(values: dict[str, str]) -> None:
    path = os.environ.get("GITHUB_OUTPUT")
    if not path:
        return
    with open(path, "a", encoding="utf-8") as handle:
        for key, value in values.items():
            if "\n" in value:
                fail(f"Refusing to write multiline output {key}")
            handle.write(f"{key}={value}\n")


def finish(action: str, topic_url: str = "", topic_id: str = "") -> None:
    github_output({"action": action, "topic-url": topic_url, "topic-id": topic_id})
    raise SystemExit(0)


def auth_headers() -> dict[str, str]:
    headers = {}
    key = os.environ.get("DISCOURSE_API_KEY", "")
    username = os.environ.get("DISCOURSE_API_USERNAME", "")
    if key:
        headers["Api-Key"] = header_safe("DISCOURSE_API_KEY", key)
    if username:
        headers["Api-Username"] = header_safe("DISCOURSE_API_USERNAME", username)
    return headers


def request(method: str, url: str, payload: Optional[dict] = None) -> tuple[int, dict]:
    with tempfile.NamedTemporaryFile(delete=False) as handle:
        out_path = handle.name
    cmd = [
        "curl",
        "-g",
        "-sS",
        "--max-time",
        "30",
        "--connect-timeout",
        "10",
        "-X",
        method,
        "-o",
        out_path,
        "-w",
        "%{http_code}",
        "-H",
        "Accept: application/json",
        "-A",
        USER_AGENT,
        url,
    ]
    for key, value in auth_headers().items():
        cmd.extend(["-H", f"{key}: {value}"])
    if payload is not None:
        cmd.extend(
            [
                "-H",
                "Content-Type: application/json",
                "--data-binary",
                json.dumps(payload, ensure_ascii=False),
            ]
        )
    try:
        proc = subprocess.run(cmd, capture_output=True, check=False)
        code_text = proc.stdout.decode().strip()
        with open(out_path, encoding="utf-8") as handle:
            body = handle.read()
    finally:
        os.unlink(out_path)
    if proc.returncode != 0 or not code_text.isdigit():
        detail = proc.stderr.decode().strip() or "no stderr"
        raise RequestError(f"Request to Discourse failed ({proc.returncode}): {detail}")
    try:
        parsed = json.loads(body) if body.strip() else {}
    except json.JSONDecodeError:
        parsed = {"_raw": body[:500]}
    if not isinstance(parsed, dict):
        parsed = {"_raw": body[:500]}
    return int(code_text), parsed


def errors_text(payload: dict) -> str:
    errors = payload.get("errors")
    if isinstance(errors, list):
        return "; ".join(str(item) for item in errors)
    if isinstance(errors, dict):
        parts = []
        for key, value in errors.items():
            if isinstance(value, list):
                parts.append(f"{key}: {', '.join(str(item) for item in value)}")
            else:
                parts.append(f"{key}: {value}")
        return "; ".join(parts)
    if errors:
        return str(errors)
    raw = payload.get("_raw")
    if raw:
        return str(raw)
    return json.dumps(payload)[:500]


def topic_url(base_url: str, slug: str, topic_id: object) -> str:
    return f"{base_url}/t/{slug}/{topic_id}"


def matching_topic(payload: dict, title: str, category_id: int) -> Optional[dict]:
    topics = payload.get("topics") or []
    if isinstance(topics, list):
        for topic in topics:
            if not isinstance(topic, dict):
                continue
            if topic.get("title") == title and topic.get("category_id") == category_id:
                return topic
    if payload.get("title") == title and payload.get("category_id") == category_id:
        return payload
    return None


def search_existing(
    base_url: str, title: str, category_id: int, dry_run: bool
) -> Optional[dict]:
    # Discourse treats # as a tag, so C# titles are searched without it.
    query = f'"{title.replace("#", "")}"'
    if category_id == DEFAULT_CATEGORY_ID:
        query = f"{query} #{RELEASES_CATEGORY_SLUG}"
    url = f"{base_url}/search.json?{urllib.parse.urlencode({'q': query})}"
    try:
        code, payload = request("GET", url)
    except RequestError as exc:
        if dry_run:
            print(f"Warning: duplicate check failed ({exc}). Showing the preview only.", file=sys.stderr)
            return None
        fail(f"Duplicate check failed, so nothing was posted: {exc}")
    if code != 200:
        message = f"Duplicate check returned HTTP {code}: {errors_text(payload)}"
        if dry_run:
            print(f"Warning: {message} Showing the preview only.", file=sys.stderr)
            return None
        fail(f"{message} Nothing was posted.")
    return matching_topic(payload, title, category_id)


def report_existing(base_url: str, topic: dict, if_exists: str) -> None:
    slug = str(topic.get("slug") or "")
    topic_id = topic.get("id") or topic.get("topic_id") or ""
    url = topic_url(base_url, slug, topic_id) if slug and topic_id else ""
    if if_exists == "fail":
        fail(f"A topic with this title already exists: {url or topic_id}")
    if url:
        print(f"Topic already exists; leaving it in place: {url}")
    else:
        print("Topic already exists; leaving it in place.")
    finish("skipped", url, str(topic_id))


def create_topic(
    base_url: str,
    title: str,
    raw: str,
    category_id: int,
    idempotency_key: str,
    if_exists: str,
) -> None:
    key = os.environ.get("DISCOURSE_API_KEY", "").strip()
    username = os.environ.get("DISCOURSE_API_USERNAME", "").strip()
    if not key:
        fail(
            "DISCOURSE_API_KEY is not set. A live post needs the Discourse API key "
            "for the release bot. Dry-run does not."
        )
    if not username:
        fail(
            "Discourse API username is empty. Set api-username, or the "
            "DISCOURSE_API_USERNAME variable, to the bot user that owns the API key."
        )
    if not all(ch.isalnum() or ch in "_.-" for ch in username):
        fail(f"Discourse API username {username!r} has characters outside letters, numbers, '_', '.', and '-'")
    header_safe("DISCOURSE_API_KEY", key)
    header_safe("DISCOURSE_API_USERNAME", username)

    try:
        code, payload = request(
            "POST",
            f"{base_url}/posts.json",
            {
                "title": title,
                "raw": raw,
                "category": category_id,
                "external_id": idempotency_key,
            },
        )
    except RequestError as exc:
        fail(str(exc))
    if code in (200, 201):
        topic_id = payload.get("topic_id") or ""
        slug = str(payload.get("topic_slug") or "")
        url = topic_url(base_url, slug, topic_id) if slug and topic_id else ""
        if not url:
            fail(f"Discourse returned HTTP {code} without a topic URL: {errors_text(payload)}")
        print(f"Created {url}")
        finish("created", url, str(topic_id))

    message = errors_text(payload)
    if code == 403:
        fail(
            "Discourse refused the post (HTTP 403). "
            f"The API key user needs permission to create topics in category {category_id} "
            "(Releases (Server, Client & Tools)). "
            f"Discourse said: {message}"
        )
    if code == 422 and if_exists == "skip":
        lowered = message.lower()
        if "external" in lowered or "already been" in lowered:
            try:
                existing = lookup_external(base_url, idempotency_key, title, category_id)
            except RequestError as exc:
                fail(f"Discourse said the topic already exists, but the lookup failed: {exc}")
            if existing:
                report_existing(base_url, existing, if_exists)
            print(f"Discourse reported an existing topic ({message}). Leaving it in place.")
            finish("skipped")
    if code == 429:
        fail(f"Discourse rate limited the post (HTTP 429): {message}")
    fail(f"Discourse did not create the topic (HTTP {code}): {message}")


def lookup_external(base_url: str, idempotency_key: str, title: str, category_id: int) -> Optional[dict]:
    try:
        code, payload = request(
            "GET", f"{base_url}/t/external_id/{urllib.parse.quote(idempotency_key)}.json"
        )
    except RequestError as exc:
        fail(f"Could not look up the existing topic: {exc}")
    if code != 200:
        return None
    if payload.get("title") in (None, title) and payload.get("id"):
        payload.setdefault("title", title)
        payload.setdefault("category_id", category_id)
        return payload
    return matching_topic(payload, title, category_id)


def main() -> None:
    product = clean_text("Product", os.environ.get("PRODUCT", ""))
    version = clean_text("Version", os.environ.get("VERSION", ""))
    formatted_date = format_date(os.environ.get("RELEASE_DATE", ""))
    url = os.environ.get("RELEASE_NOTES_URL", "")
    link_text = clean_text("Link text", os.environ.get("LINK_TEXT", ""), allow_empty=True)
    title_override = clean_text("Title", os.environ.get("TITLE_OVERRIDE", ""), allow_empty=True)
    dry_run = parse_bool(os.environ.get("DRY_RUN", "false"))
    allow_internal = parse_bool(os.environ.get("ALLOW_INTERNAL", "false"))
    if_exists = os.environ.get("IF_EXISTS", "skip").strip().lower() or "skip"
    if if_exists not in ("skip", "fail"):
        fail("if-exists must be skip or fail")
    base_url = os.environ.get("DISCOURSE_BASE_URL", DEFAULT_BASE_URL).strip().rstrip("/")
    if urllib.parse.urlparse(base_url).scheme != "https":
        fail(f"Discourse base URL must be https, got {base_url!r}")
    try:
        category_id = int(os.environ.get("CATEGORY_ID", str(DEFAULT_CATEGORY_ID)))
    except ValueError:
        fail("Category id must be an integer")
    if category_id <= 0:
        fail("Category id must be a positive integer")

    title, raw, spec = build_message(product, version, formatted_date, url, link_text, title_override)
    idempotency_key = external_id_for(category_id, title)
    print(f"Title: {title}")
    print(f"Body: {raw}")
    print(f"Idempotency key: {idempotency_key}")

    if spec and spec.get("internal") and not allow_internal:
        print(
            f"::warning::{spec['key']} is Internal Only on the release procedure page. "
            "A live post is blocked unless allow-internal is true.",
            file=sys.stderr,
        )
        if not dry_run:
            fail(
                f"Refusing to post {spec['key']}: it is Internal Only. "
                "Set allow-internal to post it anyway."
            )

    existing = search_existing(base_url, title, category_id, dry_run)
    if existing:
        report_existing(base_url, existing, if_exists)
    if dry_run:
        print("Dry run: not posting.")
        finish("dry-run")
    create_topic(base_url, title, raw, category_id, idempotency_key, if_exists)


if __name__ == "__main__":
    main()
