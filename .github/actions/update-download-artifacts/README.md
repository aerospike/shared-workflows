# Update Download Artifacts

Adds a released version of a product to `apps/www/src/components/DownloadSection/artifacts.json` in
`citrusleaf/aerospike-websites` and opens a pull request with the change.

## Prerequisites

`citrusleaf/aerospike-websites` is private and in another organization, so `GITHUB_TOKEN` cannot
write to it. The action uses a GitHub App token.

1. Create a GitHub App with the repository permissions Contents: Read and write and Pull requests:
   Read and write.
2. Install it on the `citrusleaf` organization for `aerospike-websites` only.
3. In the `aerospike` organization, store its client ID as the variable
   `WEBSITE_DOWNLOADS_APP_CLIENT_ID` and a private key as the secret
   `WEBSITE_DOWNLOADS_APP_PRIVATE_KEY`, available to the calling repositories.
4. If branch rules in `aerospike-websites` restrict branch creation, allow the App to create
   `automation/download-artifacts/*` branches.

The website repository is checked out into `aerospike-websites` in the caller's workspace. Commits
are created through the GitHub API with `sign-commits: true`, so they are signed by the App.

## Inputs

| Input                | Required | Default | Description                                                                                             |
| -------------------- | -------- | ------- | ------------------------------------------------------------------------------------------------------- |
| `gh-app-client-id`   | Yes      | -       | Client ID of the GitHub App that opens pull requests in `citrusleaf/aerospike-websites`                 |
| `gh-app-private-key` | Yes      | -       | Private key of the GitHub App named by `gh-app-client-id`                                               |
| `product`            | Yes      | -       | Product key in `artifacts.json`, for example `aerospike-tools` or `enterprise/aerospike-kafka-outbound` |
| `version`            | Yes      | -       | Released version as `#.#.#` or `v#.#.#`. See [Versions](#versions)                                      |
| `dry-run`            | No       | `false` | Build and check the entry, write it to the job summary, and open no pull request                        |

## Outputs

| Output             | Description                                                       |
| ------------------ | ----------------------------------------------------------------- |
| `action`           | `added`, `replaced`, or `unchanged`                               |
| `pull-request-url` | URL of the pull request. Empty when nothing changed or on dry run |

## Versions

- `version` is `#.#.#` or `v#.#.#`. The leading `v` is dropped, so a release tag can be passed as
  it is.
- Server products take a fourth part (`8.2.1.1`). A three-part server version gets `.0` appended.
- A version can end in an iterator, `-N` or `-rcN` (`14.0.1-3`). Without one, the iterator is the
  highest one in the directory listing.

## How the entry is built

- The listing key is the version without its iterator. Server products use the first three parts,
  so `8.2.1.1` is listed under `8.2.1`.
- When the key exists, its entry is copied and replaced. Server hotfixes and iterator fixes take
  this path. Otherwise the entry with the highest lower version is copied, and the new key is
  inserted so the versions stay newest first.
- The old version in every link of the copy is replaced with the new one. The iterator, the bundled
  tools version in server file names (`_tools-14.0.0_`), and the Trino version in Trino file names
  and labels are read from the directory listing of the new release. When a listing has no match,
  the old value is kept and the step logs a warning.
- A run that produces the entry already in the file changes nothing and opens no pull request.

Directory listings come from the Apache index on `download.aerospike.com`, the storage API on
`aerospike.jfrog.io`, and the releases on `github.com`. `www.nuget.org` has no listing, so NuGet
links take only the version change.

Per-product rules are in [`products.json`](./products.json). Products that are not listed use the
defaults. A product with no entry in `artifacts.json` is added by hand once.

## Platforms and lines

A platform is one download item, such as `Ubuntu 24.04 LTS`. A line is a group of items for one
JDK or Spark version, such as `jdk21` or `spark4.1 (scala2.13)`. The pull request body lists the
platforms and lines added and removed and the files found but not added.

- Every link of the copy is checked with `HEAD`, or a one-byte `GET` when `HEAD` is refused. A
  platform whose file does not exist is removed, and a line with no platforms left is removed. When
  more than half of the links are missing and no new files are found, the step fails, because the
  release is likely not fully published.
- The directories of the release are listed, and so are:
  - the directories beside them that differ in the distro segment, such as a new codename under
    `deb/pool/` or a new `rpm/el11/`
  - the other directories and GitHub release tags of this version, such as
    `6.2.0-spark4.2-scala2.13-1-allshaded/` or `9.2.0-jdk25`
  - when the directory above the version directories has a number in its name, the same name with
    another number, such as `aerospike-spark_2.14/` next to `aerospike-spark_2.13/` for a new Scala
    version
- A file in those directories is a candidate when its name starts like a listed file name, numbers
  aside, followed by the version, and it has a file type the entry lists. `.asc`, `.sha256`, `.pom`,
  other file types the entry does not list, and `-javadoc` and `-sources` JARs are never candidates.
- A candidate is added when a listed file name differs from it in one number, which can appear more
  than once. The label is copied with that number replaced, so `ubuntu26.04` next to
  `Ubuntu 24.04 LTS` becomes `Ubuntu 26.04 LTS`. When the group name has the number, the candidate
  goes into a new group with the number replaced, so `jdk25` next to `jdk21` starts a `jdk25` line.
  New items and groups are placed next to the one they were copied from, newest first.
- A candidate whose platform was listed for an earlier version and removed since is not added.
  Neither is a candidate with no listed file name that differs in one number, such as a `-dbgsym`
  package or a new distro family.

## Example usage

Run the action after the artifacts are published. The links of the new entry are checked against
the live download locations.

```yaml
on:
  release:
    types: [published]

permissions:
  contents: read

jobs:
  update-download-artifacts:
    runs-on: ubuntu-22.04
    steps:
      - name: Update download artifacts
        uses: aerospike/shared-workflows/.github/actions/update-download-artifacts@<sha> # vX.Y.Z
        with:
          gh-app-client-id: ${{ vars.WEBSITE_DOWNLOADS_APP_CLIENT_ID }}
          gh-app-private-key: ${{ secrets.WEBSITE_DOWNLOADS_APP_PRIVATE_KEY }}
          product: aerospike-tools
          version: ${{ github.event.release.tag_name }}
```

## Tests

```bash
python3 -m unittest discover -s .github/actions/update-download-artifacts/tests
```

`test_update-download-artifacts.yaml` runs the unit tests on pull requests. A manual dispatch also
runs the action with `dry-run: true` for aerospike-tools 14.0.0 against the live download locations.
