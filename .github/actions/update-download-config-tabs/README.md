# Update Download Config Tabs

Opens a pull request in `citrusleaf/aerospike-websites` that sets the version of one product in `apps/www/src/components/DownloadSection/download.config.js`.

The action edits only the uncommented stanza whose `fullName` matches the `product` input. In that stanza it replaces the current version on every `code:` line (the Maven, Ivy, Gradle, SBT and Leiningen tabs). `minVersion` is not changed. The current version is read from the stanza's `<version>` element.

When `version` is empty, the action lists the folder for the stanza's `<groupId>` and `<artifactId>` in `jf-repo` at `https://aerospike.jfrog.io` and selects the newest folder named `MAJOR.MINOR.PATCH`. Snapshot and pre-release folders, such as `10.5.0-SNAPSHOT_<sha>` or `1.2.0-rc.1`, are skipped. The JFrog repositories are read without credentials.

| Product                       | `jf-repo`                          | Artifact                               |
| ----------------------------- | ---------------------------------- | -------------------------------------- |
| Aerospike Java Client Library | `clients-maven-prod-public-local`  | `com.aerospike:aerospike-client-jdk21` |
| Aerospike Java SDK            | `database-maven-prod-public-local` | `com.aerospike:aerospike-client-sdk`   |

The action commits through the GitHub contents API and does not check out the website repository.

## Inputs

| Input                | Required | Default | Description                                                                                                             |
| -------------------- | -------- | ------- | ----------------------------------------------------------------------------------------------------------------------- |
| `gh-app-client-id`   | Yes      |         | Client ID of the GitHub App installed on `citrusleaf/aerospike-websites`                                                |
| `gh-app-private-key` | Yes      |         | Private key of the GitHub App installed on `citrusleaf/aerospike-websites`                                              |
| `product`            | Yes      |         | Value of the stanza's `fullName` field, for example `Aerospike Java SDK`                                                |
| `jf-repo`            | No       | `""`    | JFrog repository to read the newest release from when `version` is empty, for example `clients-maven-prod-public-local` |
| `version`            | No       | `""`    | Version to set. Empty selects the newest release in `jf-repo`                                                           |

## Outputs

| Output             | Description                                                      |
| ------------------ | ---------------------------------------------------------------- |
| `changed`          | `true` when the version in the file differs from the version set |
| `previous-version` | Version in the file on `main` before the update                  |
| `pr-url`           | URL of the pull request, empty when nothing changed              |
| `version`          | Version set in the pull request                                  |

## Behavior

- The version on `main` equal to the version set: no branch or pull request is created.
- A version older than the version on `main`: the step fails. A release is newer than its own pre-releases (`1.2.0` is newer than `1.2.0-rc.1`).
- A pull request already exists, open or closed, for branch `download-config-tabs/<product-slug>-<version>`: the action reports its URL and creates nothing.
- `version` and `jf-repo` are both empty, or `jf-repo` has no release folder for the artifact: the step fails without opening a pull request.
- The stanza is missing, appears more than once, or has a `code:` line without the current version: the step fails without opening a pull request.

The job summary has the diff of `download.config.js`.

## Prerequisites

The GitHub App needs `Contents: Read and write` and `Pull requests: Read and write` on `citrusleaf/aerospike-websites`. The token is limited to that repository and those permissions. Store the client ID as a variable and the private key as a secret.

## Example Usage

Each client repository has its own workflow that runs the action on demand. The `version` input of the workflow is optional; empty selects the newest release in JFrog.

`aerospike/aerospike-client-java`:

```yaml
name: Update website download page

on:
  workflow_dispatch:
    inputs:
      version:
        description: Version to set. Empty selects the newest release in JFrog
        required: false
        default: ""

permissions: {}

jobs:
  update-download-page:
    runs-on: ubuntu-latest
    steps:
      - uses: aerospike/shared-workflows/.github/actions/update-download-config-tabs@<sha> # vX.Y.Z
        with:
          gh-app-client-id: ${{ vars.WEBSITE_DOWNLOADS_APP_CLIENT_ID }}
          gh-app-private-key: ${{ secrets.WEBSITE_DOWNLOADS_APP_PRIVATE_KEY }}
          product: Aerospike Java Client Library
          jf-repo: clients-maven-prod-public-local
          version: ${{ inputs.version }}
```

`aerospike/aerospike-client-java-sdk` uses the same workflow with these values:

```yaml
product: Aerospike Java SDK
jf-repo: database-maven-prod-public-local
```

A release job in either repository can run the same step after publishing, with `version` set to the released version.

## Running Tests

```bash
bats .github/actions/update-download-config-tabs/tests/
```
