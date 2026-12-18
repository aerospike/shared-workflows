#!/usr/bin/env python3
"""Unit tests for update_artifacts.py.

Run: python3 -m unittest discover -s .github/actions/update-download-artifacts/tests

No network: link checks and directory listings are replaced with fakes.
"""

import copy
import importlib.util
import pathlib
import sys
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parents[1] / "update_artifacts.py"
RULES = SCRIPT.parent / "products.json"
spec = importlib.util.spec_from_file_location("update_artifacts", SCRIPT)
ua = importlib.util.module_from_spec(spec)
sys.modules["update_artifacts"] = ua
spec.loader.exec_module(ua)

DL = "https://download.aerospike.com/artifacts"
JF = "https://aerospike.jfrog.io/artifactory/api/download"
STORAGE = "https://aerospike.jfrog.io/artifactory/api/storage"


def server(version, tools, distro):
    name = f"aerospike-server-enterprise_{version}_tools-{tools}_{distro}_x86_64.tgz"
    return {"os": distro, "href": f"{DL}/aerospike-server-enterprise/{version}/{name}"}


def c_client(version):
    name = f"aerospike-client-c_{version}_mac_arm64.tgz"
    return {
        "ARM64": {"macOS": [{"lib": "client", "href": f"{JF}/generic/aerospike-client-c/{version}/{name}"}]}
    }


def asmt(version, *distros):
    return {
        "Intel/AMD64": [
            {"os": label, "href": f"{DL}/asmt/{version}/asmt_{version}-1{tag}_amd64.deb"}
            for tag, label in distros
        ]
    }


def backup_service(version, *codenames):
    return {
        "Intel/AMD64": [
            {
                "os": label,
                "href": f"{JF}/deb/pool/{code}/aerospike-backup-service/aerospike-backup-service_{version}_amd64_{tag}.deb",
            }
            for code, tag, label in codenames
        ]
    }


def spark(version, line):
    items = []
    for kind, jar in (
        ("clientunshaded", "All (but Java client) shaded JAR"),
        ("allshaded", "All shaded JAR"),
    ):
        name = f"{version}-spark{line}-scala2.13-1-{kind}"
        items.append(
            {
                "jar": jar,
                "href": f"{JF}/maven/com/aerospike/aerospike-spark_2.13/{name}/aerospike-spark_2.13-{name}.jar",
            }
        )
    return items


def java(tag, jdk):
    version = tag.split("-")[0]
    base = f"https://github.com/aerospike/aerospike-client-java/releases/download/{tag}/aerospike-client-{jdk}-{version}"
    return [
        {"lib": "JAR with dependencies", "href": f"{base}-jar-with-dependencies.jar"},
        {"lib": "JAR", "href": f"{base}.jar"},
    ]


NOBLE = ("noble", "ubuntu24.04", "Ubuntu 24.04 LTS")
JAMMY = ("jammy", "ubuntu22.04", "Ubuntu 22.04 LTS")
BULLSEYE = ("bullseye", "debian11", "Debian 11")

ARTIFACTS = {
    "aerospike-server-enterprise": {
        "8.2.1": {"Intel/AMD64": [server("8.2.1.0", "14.0.0", "el9")]},
        "8.2.0": {
            "Intel/AMD64": [server("8.2.0.2", "13.2.0", "el9"), server("8.2.0.2", "13.2.0", "debian12")]
        },
    },
    "aerospike-tools": {
        "14.0.0": {
            "ARM64": [
                {
                    "os": "macOS arm64",
                    "href": f"{JF}/generic/aerospike-tools/14.0.0-rc4/aerospike-tools-14.0.0-4-macos-arm64.pkg",
                },
                {"os": "Red Hat 9", "href": f"{JF}/rpm/el9/aarch64/aerospike-tools-14.0.0-4.el9.aarch64.rpm"},
            ]
        },
    },
    "enterprise/aerospike-trino": {
        "4.8.1": [
            {
                "trino": "Trino 484",
                "href": f"{JF}/generic/aerospike-trino/4.8.1-484/aerospike-trino-4.8.1-484.zip",
            }
        ],
    },
    "aerospike-client-c": {
        "8.0.0": c_client("8.0.0"),
        "7.6.2": c_client("7.6.2"),
        "7.6.1": c_client("7.6.1"),
    },
    "asmt": {
        "2.3.1": asmt("2.3.1", ("ubuntu24.04", "Ubuntu 24.04 LTS"), ("ubuntu22.04", "Ubuntu 22.04 LTS"))
    },
    "aerospike-backup-service": {
        "3.7.1": backup_service("3.7.1", NOBLE, JAMMY),
        "3.6.0": backup_service("3.6.0", NOBLE, JAMMY, BULLSEYE),
    },
    "aerospike-spark": {"6.1.0": {"spark4.1 (scala2.13)": spark("6.1.0", "4.1")}},
    "absctl": {
        "1.3.0": {
            "Intel/AMD64": [
                {"os": "Red Hat 9", "href": f"{JF}/rpm/el9/x86_64/absctl-1.3.0-1.el9.x86_64.rpm"}
            ],
            "ARM64": [
                {
                    "os": "macOS arm64",
                    "href": f"{JF}/generic/absctl-packages/v1.3.0/absctl-1.3.0-macos-arm64.pkg",
                },
                {"os": "Red Hat 9", "href": f"{JF}/rpm/el9/aarch64/absctl-1.3.0-1.el9.aarch64.rpm"},
            ],
        }
    },
    "aerospike-client-java": {"9.1.0": {"jdk21": java("9.1.0", "jdk21"), "jdk8": java("9.1.0-jdk8", "jdk8")}},
}

LISTINGS = {
    f"{DL}/aerospike-server-enterprise/8.2.1.1/": [
        "aerospike-server-enterprise_8.2.1.1_tools-14.0.1_el9_x86_64.tgz",
        "aerospike-server-enterprise_8.2.1.1_tools-14.0.1_el9_x86_64.tgz.sha256",
    ],
    f"{DL}/aerospike-server-enterprise/8.3.0.0/": [
        "aerospike-server-enterprise_8.3.0.0_tools-15.0.0_el9_x86_64.tgz"
    ],
    f"{STORAGE}/generic/aerospike-tools/": ["14.0.0-rc4", "14.0.1-rc2", "14.0.1-rc10"],
    f"{STORAGE}/generic/aerospike-trino/": ["4.8.1-484", "4.8.2-485"],
}


def run(product, version, missing=(), listings=None):
    data = copy.deepcopy(ARTIFACTS)
    listings = {**LISTINGS, **(listings or {})}
    result = ua.update(
        data,
        product,
        version,
        ua.load_rules(RULES, product),
        exists=lambda url: url not in missing,
        lister=lambda url: listings.get(ua.listing_url(url) or ""),
    )
    return data, result


def label(item):
    return item.get("os") or item.get("jar") or item.get("lib")


def labels(group):
    return [label(item) for item in group]


class Update(unittest.TestCase):
    def test_builds_links_for_the_new_version(self):
        cases = [
            (
                "server hotfix replaces its line and finds the tools version",
                "aerospike-server-enterprise",
                "8.2.1.1",
                "replaced",
                "8.2.1",
                f"{DL}/aerospike-server-enterprise/8.2.1.1/aerospike-server-enterprise_8.2.1.1_tools-14.0.1_el9_x86_64.tgz",
            ),
            (
                "three-part server version is padded to four",
                "aerospike-server-enterprise",
                "8.3.0",
                "added",
                "8.3.0",
                f"{DL}/aerospike-server-enterprise/8.3.0.0/aerospike-server-enterprise_8.3.0.0_tools-15.0.0_el9_x86_64.tgz",
            ),
            (
                "macOS rc directory takes the highest listed iterator",
                "aerospike-tools",
                "14.0.1",
                "added",
                "14.0.1",
                f"{JF}/generic/aerospike-tools/14.0.1-rc10/aerospike-tools-14.0.1-10-macos-arm64.pkg",
            ),
            (
                "iterator in the version wins over the listing",
                "aerospike-tools",
                "14.0.1-2",
                "added",
                "14.0.1",
                f"{JF}/rpm/el9/aarch64/aerospike-tools-14.0.1-2.el9.aarch64.rpm",
            ),
            (
                "trino version comes from the listing",
                "enterprise/aerospike-trino",
                "4.8.2",
                "added",
                "4.8.2",
                f"{JF}/generic/aerospike-trino/4.8.2-485/aerospike-trino-4.8.2-485.zip",
            ),
            (
                "#.#.# input",
                "aerospike-client-c",
                "7.6.3",
                "added",
                "7.6.3",
                f"{JF}/generic/aerospike-client-c/7.6.3/aerospike-client-c_7.6.3_mac_arm64.tgz",
            ),
            (
                "v#.#.# input",
                "aerospike-client-c",
                "v7.6.3",
                "added",
                "7.6.3",
                f"{JF}/generic/aerospike-client-c/7.6.3/aerospike-client-c_7.6.3_mac_arm64.tgz",
            ),
        ]
        for name, product, version, action, key, href in cases:
            with self.subTest(name):
                data, result = run(product, version)
                self.assertEqual((result["action"], result["key"]), (action, key))
                self.assertIn(href, ua.collect_hrefs(data[product][key]))

    def test_trino_label_follows_the_link(self):
        data, _ = run("enterprise/aerospike-trino", "4.8.2")
        self.assertEqual(data["enterprise/aerospike-trino"]["4.8.2"][0]["trino"], "Trino 485")

    def test_versions_stay_newest_first(self):
        cases = [
            ("aerospike-client-c", "8.1.0", ["8.1.0", "8.0.0", "7.6.2", "7.6.1"], "8.0.0"),
            ("aerospike-client-c", "7.6.3", ["8.0.0", "7.6.3", "7.6.2", "7.6.1"], "7.6.2"),
        ]
        for product, version, order, template in cases:
            with self.subTest(version):
                data, result = run(product, version)
                self.assertEqual(list(data[product]), order)
                self.assertEqual(result["template"], template)

    def test_same_version_again_is_unchanged(self):
        data, result = run("aerospike-client-c", "8.0.0")
        self.assertEqual(result["action"], "unchanged")
        self.assertEqual(data, ARTIFACTS)

    def test_rejects_bad_input(self):
        for product, version in [
            ("aerospike-client-c", "8.0.1.2.3"),
            ("aerospike-client-c", "8.0.1-beta"),
            ("aerospike-client-c", "V8.0.1"),
            ("aerospike-new-thing", "1.0.0"),
        ]:
            with self.subTest(f"{product} {version}"), self.assertRaises(ua.UpdateError):
                run(product, version)

    def test_version_swap_respects_boundaries(self):
        self.assertEqual(
            ua.swap_version("a-1.0.0/b_11.0.0_2.1.0.0_1.0.0.1-1.0.0.deb", "1.0.0", "1.0.1"),
            "a-1.0.1/b_11.0.0_2.1.0.0_1.0.0.1-1.0.1.deb",
        )


class MissingLinks(unittest.TestCase):
    def test_missing_platform_is_removed(self):
        gone = f"{DL}/aerospike-server-enterprise/8.2.0.3/aerospike-server-enterprise_8.2.0.3_tools-13.2.0_debian12_x86_64.tgz"
        data, result = run("aerospike-server-enterprise", "8.2.0.3", missing={gone})
        self.assertEqual(labels(data["aerospike-server-enterprise"]["8.2.0"]["Intel/AMD64"]), ["el9"])
        self.assertEqual(result["removed"], ["Intel/AMD64: debian12"])

    def test_more_than_half_missing_fails_and_leaves_data_alone(self):
        data = copy.deepcopy(ARTIFACTS)
        with self.assertRaisesRegex(ua.UpdateError, "2 of 2 links not found"):
            ua.update(
                data,
                "aerospike-server-enterprise",
                "8.2.0.3",
                ua.load_rules(RULES, "aerospike-server-enterprise"),
                exists=lambda url: False,
                lister=lambda url: None,
            )
        self.assertEqual(data, ARTIFACTS)


class NewPlatforms(unittest.TestCase):
    def test_detects_platforms(self):
        asmt_dir = f"{DL}/asmt/2.3.2/"
        asmt_files = ["asmt_2.3.2-1ubuntu24.04_amd64.deb", "asmt_2.3.2-1ubuntu22.04_amd64.deb"]
        pool = f"{STORAGE}/deb/pool/"
        backup = "aerospike-backup-service_3.7.2_amd64"
        cases = [
            (
                "new distro in the release directory is named after its neighbor and sorted",
                "asmt",
                "2.3.2-1",
                {asmt_dir: [*asmt_files, "asmt_2.3.2-1ubuntu26.04_amd64.deb"]},
                ["Ubuntu 26.04 LTS", "Ubuntu 24.04 LTS", "Ubuntu 22.04 LTS"],
                ["Intel/AMD64: Ubuntu 26.04 LTS"],
                [],
            ),
            (
                "checksum and signature files are not added",
                "asmt",
                "2.3.2-1",
                {asmt_dir: [*asmt_files, *(f"{f}{s}" for f in asmt_files for s in (".asc", ".sha256"))]},
                ["Ubuntu 24.04 LTS", "Ubuntu 22.04 LTS"],
                [],
                [],
            ),
            (
                "files that differ from every listed file name in more than numbers and architecture are reported",
                "asmt",
                "2.3.2-1",
                {
                    asmt_dir: [
                        *asmt_files,
                        "asmt_2.3.2-1ubuntu24.04_amd64-dbgsym.deb",
                        "asmt_2.3.2-1ubuntu26.04_amd32.deb",
                    ]
                },
                ["Ubuntu 24.04 LTS", "Ubuntu 22.04 LTS"],
                [],
                ["no listed file name differs", "no listed file name differs"],
            ),
            (
                "new codename directory beside the release's directories is found",
                "aerospike-backup-service",
                "3.7.2",
                {
                    pool: ["noble", "jammy", "resolute"],
                    f"{pool}resolute/aerospike-backup-service/": [
                        f"{backup}_ubuntu26.04.deb",
                        f"{backup}_ubuntu26.04.deb.asc",
                    ],
                },
                ["Ubuntu 26.04 LTS", "Ubuntu 24.04 LTS", "Ubuntu 22.04 LTS"],
                ["Intel/AMD64: Ubuntu 26.04 LTS"],
                [],
            ),
            (
                "new architecture moves to that architecture's group with the label's architecture replaced",
                "absctl",
                "1.3.1",
                {
                    f"{STORAGE}/generic/absctl-packages/v1.3.1/": [
                        "absctl-1.3.1-macos-arm64.pkg",
                        "absctl-1.3.1-macos-x86_64.pkg",
                    ]
                },
                ["macOS x86_64", "Red Hat 9"],
                ["Intel/AMD64: macOS x86_64"],
                [],
            ),
            (
                "platform listed for an earlier version and removed since is reported, not added",
                "aerospike-backup-service",
                "3.7.2",
                {
                    pool: ["noble", "jammy", "bullseye"],
                    f"{pool}bullseye/aerospike-backup-service/": [f"{backup}_debian11.deb"],
                },
                ["Ubuntu 24.04 LTS", "Ubuntu 22.04 LTS"],
                [],
                ["listed for an earlier version"],
            ),
        ]
        for name, product, version, listings, expected, added, unplaced in cases:
            with self.subTest(name):
                data, result = run(product, version, listings=listings)
                key = result["key"]
                self.assertEqual(labels(data[product][key]["Intel/AMD64"]), expected)
                self.assertEqual(result["added"], added)
                self.assertEqual(len(result["unplaced"]), len(unplaced))
                for reason, reported in zip(unplaced, result["unplaced"]):
                    self.assertIn(reason, reported)


class NewLines(unittest.TestCase):
    def test_detects_lines(self):
        def spark_listings(*pairs):
            scalas = sorted({scala for _, scala in pairs})
            listings = {
                f"{STORAGE}/maven/com/aerospike/": [
                    "aerospike-client",
                    *(f"aerospike-spark_{s}" for s in scalas),
                ]
            }
            for line, scala in pairs:
                folder = f"{STORAGE}/maven/com/aerospike/aerospike-spark_{scala}/"
                for kind in ("allshaded", "clientunshaded"):
                    d = f"6.2.0-spark{line}-scala{scala}-1-{kind}"
                    listings.setdefault(folder, []).append(d)
                    name = f"aerospike-spark_{scala}-{d}"
                    listings[f"{folder}{d}/"] = [f"{name}.jar", f"{name}.jar.sha256", f"{name}.pom"]
            return listings

        releases = "https://api.github.com/repos/aerospike/aerospike-client-java/releases"
        jdk25 = ["aerospike-client-jdk25-9.2.0.jar", "aerospike-client-jdk25-9.2.0-jar-with-dependencies.jar"]
        cases = [
            (
                "new Spark line gets its own group, newest first, items in the neighbor's order",
                "aerospike-spark",
                "6.2.0",
                spark_listings(("4.1", "2.13"), ("4.2", "2.13")),
                set(),
                {
                    "spark4.2 (scala2.13)": ["All (but Java client) shaded JAR", "All shaded JAR"],
                    "spark4.1 (scala2.13)": ["All (but Java client) shaded JAR", "All shaded JAR"],
                },
            ),
            (
                "new Scala version under a new Maven artifact gets its own group",
                "aerospike-spark",
                "6.2.0",
                spark_listings(("4.1", "2.13"), ("4.1", "2.14")),
                set(),
                {
                    "spark4.1 (scala2.14)": ["All (but Java client) shaded JAR", "All shaded JAR"],
                    "spark4.1 (scala2.13)": ["All (but Java client) shaded JAR", "All shaded JAR"],
                },
            ),
            (
                "new Spark line and Scala version at once get one group with both numbers replaced",
                "aerospike-spark",
                "6.2.0",
                spark_listings(("4.1", "2.13"), ("4.2", "2.14")),
                set(),
                {
                    "spark4.2 (scala2.14)": ["All (but Java client) shaded JAR", "All shaded JAR"],
                    "spark4.1 (scala2.13)": ["All (but Java client) shaded JAR", "All shaded JAR"],
                },
            ),
            (
                "Spark line replaced by a new one does not fail as unpublished",
                "aerospike-spark",
                "6.2.0",
                spark_listings(("4.2", "2.13")),
                {h.replace("6.1.0", "6.2.0") for h in ua.collect_hrefs(spark("6.1.0", "4.1"))},
                {"spark4.2 (scala2.13)": ["All (but Java client) shaded JAR", "All shaded JAR"]},
            ),
            (
                "new JDK line from another release tag of the version, dropped JDK line removed",
                "aerospike-client-java",
                "9.2.0",
                {
                    f"{releases}?per_page=100": ["9.2.0", "9.2.0-jdk25", "9.1.0"],
                    f"{releases}/tags/9.2.0": [
                        "aerospike-client-jdk21-9.2.0.jar",
                        "aerospike-client-jdk21-9.2.0-jar-with-dependencies.jar",
                    ],
                    f"{releases}/tags/9.2.0-jdk25": [
                        *jdk25,
                        "aerospike-client-jdk25-9.2.0.jar.asc",
                        "aerospike-client-jdk25-9.2.0-javadoc.jar",
                        "aerospike-client-jdk25-9.2.0-sources.jar",
                    ],
                },
                {h.replace("9.1.0", "9.2.0") for h in ua.collect_hrefs(java("9.1.0-jdk8", "jdk8"))},
                {"jdk25": ["JAR with dependencies", "JAR"], "jdk21": ["JAR with dependencies", "JAR"]},
            ),
        ]
        for name, product, version, listings, missing, expected in cases:
            with self.subTest(name):
                data, result = run(product, version, missing=missing, listings=listings)
                entry = data[product][result["key"]]
                self.assertEqual({k: [label(i) for i in v] for k, v in entry.items()}, expected)
                self.assertEqual(list(entry), list(expected))
                self.assertEqual(result["unplaced"], [])
                self.assertEqual(result["warnings"], [])

    def test_number_missing_from_label_and_group_is_reported(self):
        folder = f"{STORAGE}/maven/com/aerospike/aerospike-spark_2.13/"
        rebuilt = "6.2.0-spark4.1-scala2.13-2-allshaded"
        listings = {folder: [rebuilt], f"{folder}{rebuilt}/": [f"aerospike-spark_2.13-{rebuilt}.jar"]}
        data, result = run("aerospike-spark", "6.2.0", listings=listings)
        self.assertEqual(result["added"], [])
        self.assertEqual(len(result["unplaced"]), 1)
        self.assertIn("nor its group has 1", result["unplaced"][0])

    def test_more_than_half_missing_with_nothing_new_fails(self):
        with self.assertRaisesRegex(ua.UpdateError, "no new files found"):
            run(
                "aerospike-spark",
                "6.2.0",
                missing={h.replace("6.1.0", "6.2.0") for h in ua.collect_hrefs(spark("6.1.0", "4.1"))},
            )


class ListingUrl(unittest.TestCase):
    def test_maps_hosts_to_their_listing(self):
        cases = [
            (f"{DL}/asmt/2.3.2/", f"{DL}/asmt/2.3.2/"),
            (f"{JF}/generic/aerospike-tools/", f"{STORAGE}/generic/aerospike-tools/"),
            ("https://aerospike.jfrog.io/artifactory/generic/x/", f"{STORAGE}/generic/x/"),
            (
                "https://github.com/aerospike/aerospike-client-java/releases/download/9.1.0-jdk8/",
                "https://api.github.com/repos/aerospike/aerospike-client-java/releases/tags/9.1.0-jdk8",
            ),
            ("https://www.nuget.org/api/v2/package/Aerospike.Client/", None),
        ]
        for url, expected in cases:
            with self.subTest(url):
                self.assertEqual(ua.listing_url(url), expected)


if __name__ == "__main__":
    unittest.main()
