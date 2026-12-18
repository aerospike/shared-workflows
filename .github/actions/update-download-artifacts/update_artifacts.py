#!/usr/bin/env python3
"""Add one released version of a product to the website download listing.

    ./update_artifacts.py --file artifacts.json --product aerospike-tools --version 14.0.1-3

The new entry is a copy of the closest existing entry of the product with the old version
replaced. Values that change per release (package iterator, bundled tools version, Trino
version) are read again from directory listings. Links that do not exist are dropped, and files
of the release that the copy does not list are added when their platform can be named. Writes
action, key and changed to GITHUB_OUTPUT.
"""

import argparse
import concurrent.futures
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

VERSION_RE = re.compile(r"^v?(?P<base>\d+(?:\.\d+){1,3})(?:-(?:rc)?(?P<iterator>\d+))?$")
NUMBER_RE = re.compile(r"\d+(?:\.\d+)*")
USER_AGENT = "aerospike-shared-workflows/update-download-artifacts"
VERSION_MARK = "\x00version\x00"
MAVEN_EXTRAS = ("-javadoc.", "-sources.")
ARCHES = {"x86_64": "intel", "amd64": "intel", "aarch64": "arm", "arm64": "arm"}
ARCH_LABELS = {"intel": "x86_64", "arm": "arm64"}
ARCH_RE = re.compile(r"(?<![A-Za-z0-9])(?:x86_64|amd64|aarch64|arm64)(?![A-Za-z0-9])")
PIECE_RE = re.compile(f"({ARCH_RE.pattern}|{NUMBER_RE.pattern})")

# The trino token in products.json also ends in `-NNN/` or `-NNN.`, so the iterator must not
# match a bare `/` or `.` after the version.
ITERATOR_TOKEN = {
    "name": "iterator",
    "patterns": [
        {"before": "{version}-rc", "value": r"\d+", "after": "/"},
        {
            "before": "{version}-",
            "value": r"\d+",
            "after": r"ubuntu|debian|\.el\d|\.amzn|\.noarch|\.x86_64|\.aarch64|_|-macos",
        },
    ],
}


class UpdateError(Exception):
    pass


def version_key(text):
    return tuple(int(p) for p in re.findall(r"\d+", text))


def placeholder(name):
    return f"\x00{name}\x00"


def token_regex(pattern, version):
    before = pattern["before"].replace("{version}", re.escape(version))
    return re.compile(f"(?:{before})({pattern['value']})(?={pattern['after']})")


def load_rules(path, product):
    with open(path, encoding="utf-8") as handle:
        rules = json.load(handle).get(product, {})
    return {
        "key-parts": rules.get("key-parts"),
        "pad-to": rules.get("pad-to"),
        "tokens": [ITERATOR_TOKEN, *rules.get("tokens", [])],
    }


def request(url, method, headers=None):
    headers = {"User-Agent": USER_AGENT, **(headers or {})}
    if urllib.parse.urlsplit(url).hostname == "api.github.com" and os.environ.get("GITHUB_TOKEN"):
        headers["Authorization"] = f"Bearer {os.environ['GITHUB_TOKEN']}"
    return urllib.request.urlopen(urllib.request.Request(url, method=method, headers=headers), timeout=30)


def url_exists(url, attempts=3):
    """HEAD the URL, retrying 5xx and network errors. 403 and 405 fall back to a one-byte GET."""
    for attempt in range(attempts):
        try:
            with request(url, "HEAD") as resp:
                return 200 <= resp.status < 300
        except urllib.error.HTTPError as err:
            if err.code in (403, 405):
                try:
                    with request(url, "GET", {"Range": "bytes=0-0"}) as resp:
                        return 200 <= resp.status < 300
                except urllib.error.HTTPError as get_err:
                    if get_err.code < 500:
                        return False
            elif err.code < 500:
                return False
        except (urllib.error.URLError, TimeoutError):
            pass
        time.sleep(2**attempt)
    return False


def listing_url(dir_url):
    """The URL that lists a directory, or None for hosts without listings (NuGet)."""
    parsed = urllib.parse.urlsplit(dir_url)
    if parsed.hostname == "download.aerospike.com":
        return dir_url
    if parsed.hostname == "aerospike.jfrog.io":
        for prefix in ("/artifactory/api/download/", "/artifactory/"):
            if parsed.path.startswith(prefix):
                path = "/artifactory/api/storage/" + parsed.path[len(prefix) :]
                return urllib.parse.urlunsplit((parsed.scheme, parsed.netloc, path, "", ""))
    if parsed.hostname == "github.com":
        m = re.fullmatch(r"/([^/]+)/([^/]+)/releases/download/(?:([^/]+)/)?", parsed.path)
        if m and m[3]:
            return f"https://api.github.com/repos/{m[1]}/{m[2]}/releases/tags/{m[3]}"
        if m:
            return f"https://api.github.com/repos/{m[1]}/{m[2]}/releases?per_page=100"
    return None


def list_directory(dir_url):
    api = listing_url(dir_url)
    if api is None:
        return None
    try:
        with request(api, "GET") as resp:
            body = resp.read().decode("utf-8", "replace")
    except (urllib.error.URLError, TimeoutError):
        return None
    if "/api/storage/" in api or "api.github.com" in api:
        try:
            data = json.loads(body)
        except ValueError:
            return None
        if isinstance(data, list):
            return [release["tag_name"] for release in data]
        if "api.github.com" in api:
            return [asset["name"] for asset in data.get("assets", [])]
        return [child["uri"].strip("/") for child in data.get("children", [])]
    names = re.findall(r'href="([^"?#][^"]*)"', body)
    return [urllib.parse.unquote(n).strip("/") for n in names if not n.startswith(("/", "http"))]


def tokenize(text, tokens, version):
    """Replace token values in text with placeholders. Returns the text and the old values."""
    found = {}
    for token in tokens:
        for pattern in token["patterns"]:

            def swap(match, name=token["name"]):
                found.setdefault(name, match.group(1))
                start = match.start(1) - match.start(0)
                whole = match.group(0)
                return whole[:start] + placeholder(name) + whole[start + len(match.group(1)) :]

            text = token_regex(pattern, version).sub(swap, text)
    return text, found


def swap_version(text, old, new):
    return re.sub(rf"(?<![\d.]){re.escape(old)}(?!\.?\d)", new, text)


def discover(href, token, resolved, lister):
    """Newest value of a token in the listing of the directory that holds its first path segment."""
    parsed = urllib.parse.urlsplit(href)
    segments = parsed.path.split("/")
    marker = placeholder(token["name"])
    for idx, segment in enumerate(segments):
        if marker not in segment:
            continue
        names = lister(
            urllib.parse.urlunsplit((parsed.scheme, parsed.netloc, "/".join(segments[:idx]) + "/", "", ""))
        )
        if names is None:
            return None
        value_rx = "|".join(f"(?:{p['value']})" for p in token["patterns"])
        pattern, grouped = "", False
        for part in re.split("(\x00[^\x00]+\x00)", segment):
            if part == marker:
                pattern += r"\1" if grouped else f"({value_rx})"
                grouped = True
            elif part.startswith("\x00"):
                other = part.strip("\x00")
                pattern += re.escape(resolved[other]) if other in resolved else ".+?"
            else:
                pattern += re.escape(part)
        values = [m.group(1) for name in names if (m := re.fullmatch(pattern, name))]
        return max(values, key=version_key) if values else None
    return None


def build_item(item, ctx):
    tokenized, old_values = tokenize(item["href"], ctx["rules"]["tokens"], ctx["old"])
    tokenized = swap_version(tokenized, ctx["old"], ctx["new"])

    resolved = {}
    if "iterator" in old_values:
        ctx["iterator-used"] = True
        if ctx["iterator"] is not None:
            resolved["iterator"] = ctx["iterator"]
    for token in ctx["rules"]["tokens"]:
        name = token["name"]
        if name not in old_values or name in resolved:
            continue
        value = discover(tokenized, token, resolved, ctx["lister"])
        if value is None:
            value = old_values[name]
            ctx["warnings"].append(f"{name}: no listing match for {item['href']}, kept {value}")
        resolved[name] = value

    for name, new_value in resolved.items():
        tokenized = tokenized.replace(placeholder(name), new_value)
    return relabel(item, tokenized, old_values, resolved, ctx["rules"]["tokens"])


def relabel(item, href, old_values, new_values, tokens):
    """Copy of item with href set and token values in label fields replaced."""
    new_item = {}
    for key, value in item.items():
        if key == "href":
            value = href
        elif isinstance(value, str):
            for token in tokens:
                name = token["name"]
                if key in token.get("fields", []) and name in old_values and name in new_values:
                    value = value.replace(old_values[name], new_values[name])
        new_item[key] = value
    return new_item


def map_items(node, fn):
    if isinstance(node, dict) and "href" in node:
        return fn(node)
    if isinstance(node, dict):
        return {k: map_items(v, fn) for k, v in node.items()}
    if isinstance(node, list):
        return [map_items(v, fn) for v in node]
    return node


def collect_hrefs(node):
    hrefs = []
    map_items(node, lambda item: hrefs.append(item["href"]) or item)
    return hrefs


def iter_groups(node, path=()):
    """Yield (path, list of items) for every list of download items in an entry."""
    if isinstance(node, list):
        yield path, node
    elif isinstance(node, dict) and "href" not in node:
        for key, value in node.items():
            yield from iter_groups(value, (*path, key))


def place_group(entry, path, beside, after):
    """The item list at path. A missing group is created next to the group at beside.

    Returns None when the entry has another shape at path.
    """
    node = entry
    for idx, key in enumerate(path):
        if not isinstance(node, dict):
            return None
        if key not in node:
            items = list(node.items())
            anchor = beside[idx] if beside[:idx] == path[:idx] and idx < len(beside) else None
            pos = next((i for i, (k, _) in enumerate(items) if k == anchor), None)
            pos = len(items) if pos is None else pos + after
            items.insert(pos, (key, [] if idx == len(path) - 1 else {}))
            node.clear()
            node.update(items)
        node = node[key]
    return node if isinstance(node, list) else None


def find_group(entry, path):
    node = entry
    for key in path:
        if not isinstance(node, dict) or key not in node:
            return None
        node = node[key]
    return node if isinstance(node, list) else None


def any_numbers(text):
    """Regex for text with every number in it allowed to be any number."""
    return "".join(
        r"\d+(?:\.\d+)*" if NUMBER_RE.fullmatch(p) else re.escape(p)
        for p in re.split(f"({NUMBER_RE.pattern})", text)
    )


def replace_number(text, old, new):
    return re.sub(rf"(?<![\d.]){re.escape(old)}(?![\d.])", new, text)


def drop_hrefs(node, hrefs):
    if isinstance(node, list):
        return [v for v in (drop_hrefs(v, hrefs) for v in node) if v is not None]
    if isinstance(node, dict) and "href" in node:
        return None if node["href"] in hrefs else node
    kept = {k: drop_hrefs(v, hrefs) for k, v in node.items()}
    return {k: v for k, v in kept.items() if v not in ([], {})}


def label(item):
    return item.get("os") or " ".join(str(v) for k, v in item.items() if k != "href")


def detect_old_version(template, key):
    """The version the template's links use, which can be longer than its key (8.2.1 -> 8.2.1.0)."""
    rx = re.compile(rf"(?<![\d.]){re.escape(key)}(?:\.\d+)*(?!\.?\d)")
    counts = {}
    for href in collect_hrefs(template):
        for m in rx.finditer(href):
            counts[m.group(0)] = counts.get(m.group(0), 0) + 1
    if not counts:
        raise UpdateError(f"no link in the template entry {key} contains its own version")
    return max(counts, key=lambda v: (counts[v], len(v)))


def signature(href, tokens, version):
    """File name with the version and token values replaced, the same for every release of a platform."""
    text, values = tokenize(href.rsplit("/", 1)[-1], tokens, version)
    return swap_version(text, version, VERSION_MARK), values


def learn_platforms(versions, tokens):
    """Map each file-name signature in the product's history to its group, item, token values, and index."""
    known = {}
    for key, entry in versions.items():
        try:
            version = detect_old_version(entry, key)
        except UpdateError:
            continue
        for path, items in iter_groups(entry):
            for index, item in enumerate(items):
                sig, values = signature(item["href"], tokens, version)
                known.setdefault(sig, (path, item, values, index))
    return known


def differences(sig, other):
    """Numbers and architecture that differ between two signatures with the same text otherwise.

    Returns ({(old number, new number)}, (old arch, new arch) or None), or None when the names differ
    in text.
    """
    new_pieces, old_pieces = PIECE_RE.split(sig), PIECE_RE.split(other)
    if len(new_pieces) != len(old_pieces) or new_pieces[0::2] != old_pieces[0::2]:
        return None
    numbers, arch = set(), None
    for new, old in zip(new_pieces[1::2], old_pieces[1::2]):
        if new == old:
            continue
        if new in ARCHES and old in ARCHES:
            arch = (ARCHES[old], ARCHES[new])
        else:
            numbers.add((old, new))
    return numbers, arch


def neighbor(sig, known, present):
    """The known signature closest to sig: present first, then closest numbers.

    Returns (signature, number pairs, architecture pair or None).
    """
    matches = []
    for other in known:
        diff = differences(sig, other)
        if diff is None:
            continue
        numbers, arch = diff
        distance = sum(
            next((abs(x - y) for x, y in zip(version_key(old), version_key(new)) if x != y), 0)
            for old, new in numbers
        )
        matches.append((other not in present, distance, other, numbers, arch))
    return min(matches, key=lambda m: m[:3])[2:] if matches else None


def arch_groups(known):
    """The top-level group that holds most items of each architecture, such as intel -> Intel/AMD64."""
    counts = {}
    for path, item, _, _ in known.values():
        m = ARCH_RE.search(item["href"].rsplit("/", 1)[-1])
        if m and path:
            groups = counts.setdefault(ARCHES[m.group(0)], {})
            groups[path[0]] = groups.get(path[0], 0) + 1
    return {arch: max(groups, key=groups.get) for arch, groups in counts.items()}


def repo_depth(parsed):
    """Number of leading path segments that name the repository, or None for hosts without siblings."""
    if parsed.hostname == "aerospike.jfrog.io":
        return 5 if parsed.path.startswith("/artifactory/api/download/") else 3
    if parsed.hostname == "download.aerospike.com":
        return 3
    return None


def sibling_dirs(dirs, version, lister):
    """Directories beside the release's directories that differ in the first varying segment (distro)."""
    groups = {}
    for url in dirs:
        parsed = urllib.parse.urlsplit(url)
        depth = repo_depth(parsed)
        if depth is None:
            continue
        segments = parsed.path.split("/")
        groups.setdefault((parsed.scheme, parsed.netloc, len(segments), tuple(segments[:depth])), []).append(
            segments
        )
    found = set()
    for (scheme, netloc, _, _), seg_lists in groups.items():
        varying = [
            i
            for i in range(len(seg_lists[0]))
            if len({s[i] for s in seg_lists}) > 1 and not any(version in s[i] for s in seg_lists)
        ]
        if not varying:
            continue
        pos, others = varying[0], varying[1:]
        names = lister(urllib.parse.urlunsplit((scheme, netloc, "/".join(seg_lists[0][:pos]) + "/", "", "")))
        known = {s[pos] for s in seg_lists}
        combos = {tuple(s[i] for i in others) for s in seg_lists}
        for name in names or []:
            if name in known:
                continue
            for combo in combos:
                segments = list(seg_lists[0])
                segments[pos] = name
                for i, value in zip(others, combo):
                    segments[i] = value
                found.add(urllib.parse.urlunsplit((scheme, netloc, "/".join(segments), "", "")))
    return sorted(found)


def release_files(hrefs, missing, version, lister, warnings):
    """URLs of files of this release in its directories, their sibling directories (a new distro), and
    the other directories or release tags of this version (a new JDK or Spark line). When the directory
    above a version directory has a number (aerospike-spark_2.13), the same name with another number
    is searched too (a new Scala version).

    A file counts when its name starts like a listed file name, numbers aside, followed by the version,
    and ends in a file type the entry lists, so checksum and signature files never count. Javadoc and
    sources JARs never count either.
    """
    patterns, types = set(), set()
    for href in hrefs:
        name = href.rsplit("/", 1)[-1]
        m = re.search(rf"(?<![\d.]){re.escape(version)}(?!\.?\d)", name)
        if m:
            patterns.add(any_numbers(name[: m.start()]) + re.escape(version) + r"(?!\.?\d)")
        if "." in name:
            types.add("." + name.rsplit(".", 1)[-1])
    matchers = [re.compile(p) for p in patterns]
    dirs = sorted({href.rsplit("/", 1)[0] + "/" for href in hrefs})
    published = {href.rsplit("/", 1)[0] + "/" for href in hrefs if href not in missing}
    version_dirs = set()
    for url in dirs:
        parent, last = url.rstrip("/").rsplit("/", 1)
        m = re.search(rf"(?<![\d.]){re.escape(version)}(?!\.?\d)", last)
        if not m:
            continue
        start = re.compile(re.escape(last[: m.start()] + version) + r"(?!\.?\d)")
        parents = {parent}
        grandparent, parent_name = parent.rsplit("/", 1)
        if NUMBER_RE.search(parent_name):
            similar = re.compile(any_numbers(parent_name))
            parents.update(
                f"{grandparent}/{n}" for n in lister(grandparent + "/") or [] if similar.fullmatch(n)
            )
        for folder in sorted(parents):
            version_dirs.update(
                f"{folder}/{name}/" for name in lister(folder + "/") or [] if start.match(name)
            )
    files = []
    for url in dirs + sorted(version_dirs - set(dirs)) + sibling_dirs(dirs, version, lister):
        names = lister(url)
        if names is None:
            if url in published and listing_url(url) is not None:
                warnings.append(f"could not list {url}, new platforms there are not detected")
            continue
        for name in names:
            if not name.endswith(tuple(types)) or any(extra in name for extra in MAVEN_EXTRAS):
                continue
            if any(m.match(name) for m in matchers):
                files.append(url + name)
    return files


def add_platforms(entry, files, ctx, known):
    """Add files of platforms and lines the product never listed, copied from the listed file name that
    differs from them in the fewest numbers and architecture.

    Every changed number must appear in the label or the group name, and is replaced there, so jdk21
    to jdk25 starts a jdk25 group. An architecture change moves the item to that architecture's group
    and replaces the architecture in the label. Returns the added labels and the files that were not
    added, with the reason.
    """
    tokens = ctx["rules"]["tokens"]
    present = {signature(h, tokens, ctx["new"])[0] for h in collect_hrefs(entry)}
    groups_by_arch = arch_groups(known)
    created = {}
    added, unplaced = [], []
    for url in files:
        sig, values = signature(url, tokens, ctx["new"])
        if sig in present:
            continue
        if sig in known:
            unplaced.append(f"`{url}`: listed for an earlier version and removed since")
            continue
        match = neighbor(sig, known, present)
        if match is None:
            unplaced.append(f"`{url}`: no listed file name differs from it only in numbers or architecture")
            continue
        other, numbers, arch = match
        path, item, old_values, rank = known[other]
        new_item = relabel(item, url, old_values, values, tokens)
        new_path = list(path)
        absent = []
        for old, new in sorted(numbers):
            found = False
            for key, value in new_item.items():
                if key != "href" and isinstance(value, str):
                    new_item[key] = replace_number(value, old, new)
                    found = found or new_item[key] != value
            for i, key in enumerate(new_path):
                new_path[i] = replace_number(key, old, new)
                found = found or new_path[i] != key
            if not found:
                absent.append(old)
        if absent:
            unplaced.append(f"`{url}`: neither the label {label(item)} nor its group has {', '.join(absent)}")
            continue
        if arch:
            old_arch, new_arch = arch
            if new_path and new_path[0] == groups_by_arch.get(old_arch) and new_arch in groups_by_arch:
                new_path[0] = groups_by_arch[new_arch]
            for key, value in new_item.items():
                if key != "href" and isinstance(value, str):
                    new_item[key] = ARCH_RE.sub(
                        lambda m: ARCH_LABELS[new_arch] if ARCHES[m.group(0)] == old_arch else m.group(0),
                        value,
                    )
            if tuple(new_path) == path and all(new_item[k] == item[k] for k in item if k != "href"):
                unplaced.append(
                    f"`{url}`: neither the label {label(item)} nor its group names the architecture"
                )
                continue
        new_path = tuple(new_path)
        newer = any(version_key(new) > version_key(old) for old, new in numbers)
        existed = find_group(entry, new_path) is not None
        group = place_group(entry, new_path, path, after=not newer)
        if group is None:
            unplaced.append(f"`{url}`: the entry has no group {' / '.join(new_path)}")
            continue
        if new_path == path:
            index = next(
                (i for i, it in enumerate(group) if signature(it["href"], tokens, ctx["new"])[0] == other),
                None,
            )
            index = len(group) if index is None else index + (not newer)
        elif not existed or id(group) in created:
            ranks = created.setdefault(id(group), [])
            index = sum(r < rank for r in ranks)
            ranks.insert(index, rank)
        else:
            index = min(rank, len(group))
        group.insert(index, new_item)
        present.add(sig)
        added.append(f"{' / '.join(new_path) or 'listing'}: {label(new_item)}")
    return added, unplaced


def update(data, product, version, rules, exists=url_exists, lister=list_directory):
    """Add or replace the entry for version in data. Returns a dict describing the change."""
    m = VERSION_RE.match(version.strip())
    if not m:
        raise UpdateError(
            f"version {version!r} is not #.#.# or v#.#.#, with an optional fourth part and -N or -rcN"
        )
    if product not in data:
        raise UpdateError(
            f"product {product!r} has no listing in artifacts.json, add its first entry by hand"
        )

    parts = m.group("base").split(".")
    if rules["pad-to"]:
        parts += ["0"] * (rules["pad-to"] - len(parts))
    new_key = ".".join(parts[: rules["key-parts"]] if rules["key-parts"] else parts)

    versions = data[product]
    if new_key in versions:
        template_key = new_key
    else:
        lower = [k for k in versions if version_key(k) < version_key(new_key)]
        template_key = max(lower, key=version_key) if lower else next(iter(versions))
    template = versions[template_key]

    listings = {}

    def cached_lister(url):
        if url not in listings:
            listings[url] = lister(url)
        return listings[url]

    ctx = {
        "rules": rules,
        "old": detect_old_version(template, template_key),
        "new": ".".join(parts),
        "iterator": m.group("iterator"),
        "iterator-used": False,
        "lister": cached_lister,
        "warnings": [],
    }
    entry = map_items(template, lambda item: build_item(item, ctx))
    if ctx["iterator"] is not None and not ctx["iterator-used"]:
        ctx["warnings"].append(
            f"iterator {ctx['iterator']} ignored: no link in {template_key} has an iterator"
        )

    hrefs = sorted(set(collect_hrefs(entry)))
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        missing = [h for h, ok in zip(hrefs, pool.map(exists, hrefs)) if not ok]
    removed = [
        f"{' / '.join(path) or 'listing'}: {label(item)}"
        for path, items in iter_groups(entry)
        for item in items
        if item["href"] in missing
    ]
    entry = drop_hrefs(entry, set(missing))

    files = release_files(hrefs, set(missing), ctx["new"], cached_lister, ctx["warnings"])
    added, unplaced = add_platforms(entry, files, ctx, learn_platforms(versions, rules["tokens"]))
    if len(missing) * 2 > len(hrefs) and not added:
        raise UpdateError(
            f"{len(missing)} of {len(hrefs)} links not found and no new files found, the release may not be"
            " fully published:\n  " + "\n  ".join(missing)
        )

    if versions.get(new_key) == entry:
        action = "unchanged"
    elif new_key in versions:
        versions[new_key] = entry
        action = "replaced"
    else:
        items = list(versions.items())
        pos = next((i for i, (k, _) in enumerate(items) if version_key(k) < version_key(new_key)), len(items))
        items.insert(pos, (new_key, entry))
        data[product] = dict(items)
        action = "added"
    return {
        "action": action,
        "key": new_key,
        "template": template_key,
        "entry": entry,
        "added": added,
        "removed": removed,
        "unplaced": unplaced,
        "warnings": ctx["warnings"],
    }


def summary_markdown(product, version, result):
    lines = [
        f"### {product} {version}",
        "",
        f"- Key `{result['key']}` {result['action']}, copied from `{result['template']}`.",
    ]
    sections = [
        ("Platforms and lines added", result["added"]),
        ("Platforms and lines removed, no file found", result["removed"]),
        ("Files found but not added", result["unplaced"]),
        ("Warnings", result["warnings"]),
    ]
    for title, values in sections:
        if values:
            lines.append(f"- {title}:")
            lines += [f"  - {v}" for v in values]
    lines += ["", "<details><summary>Links</summary>", ""]
    lines += [f"- {h}" for h in collect_hrefs(result["entry"])]
    lines += ["", "</details>", ""]
    return "\n".join(lines)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--file", required=True, help="Path to artifacts.json")
    parser.add_argument("--product", required=True, help="Top-level key in artifacts.json")
    parser.add_argument(
        "--version", required=True, help="#.#.# or v#.#.#, for example 2.4.0, v2.4.0, 8.2.1.1, 14.0.1-3"
    )
    parser.add_argument(
        "--rules", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "products.json")
    )
    parser.add_argument("--summary", help="Append a Markdown summary to this file")
    args = parser.parse_args(argv)

    with open(args.file, encoding="utf-8") as handle:
        data = json.load(handle)
    try:
        result = update(data, args.product, args.version, load_rules(args.rules, args.product))
    except UpdateError as err:
        print(f"::error::{args.product} {args.version}: {err}", file=sys.stderr)
        return 1

    for warning in result["warnings"]:
        print(f"::warning::{warning}")
    if result["action"] != "unchanged":
        with open(args.file, "w", encoding="utf-8") as handle:
            json.dump(data, handle, indent=4, ensure_ascii=False)
            handle.write("\n")

    text = summary_markdown(args.product, args.version, result)
    print(text)
    if args.summary:
        with open(args.summary, "a", encoding="utf-8") as handle:
            handle.write(text)

    output = os.environ.get("GITHUB_OUTPUT")
    if output:
        with open(output, "a", encoding="utf-8") as handle:
            handle.write(f"action={result['action']}\n")
            handle.write(f"key={result['key']}\n")
            handle.write(f"changed={'false' if result['action'] == 'unchanged' else 'true'}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
