# Update Download Config Major Version

Opens a pull request in `citrusleaf/aerospike-websites` that sets the Go module major version (`/vN`) of one product in `apps/www/src/components/DownloadSection/download.config.js`.

The action edits only the uncommented stanza whose `fullName` matches the `product` input. In that stanza it replaces `<module>/vN` in the `description` (the `go get` command), `apiDocumentation` and `artifacts` fields. The module path and the current major version are read from the `apiDocumentation` URL, `https://pkg.go.dev/<module>/vN`.

A pull request is opened only when a release of a newer major version exists. A minor or patch release of the major version on `main` changes nothing, so after `v9` is set, `9.0.1` and later `9.x.y` releases open no pull request. `10.x.y` is the next release that opens one.

| Product                     | Module                                     |
| --------------------------- | ------------------------------------------ |
| Aerospike Go Client Library | `github.com/aerospike/aerospike-client-go` |

The Aerospike Go Proxy Client Library is not supported. `product` must equal the stanza's `fullName` exactly, so `Aerospike Go Client Library` does not select the Go Proxy Client Library stanza, and an update of the Go Client Library leaves that stanza unchanged. With `product` set to `Aerospike Go Proxy Client Library`, the step fails because that stanza's `apiDocumentation` URL has no `/vN`.

The action commits through the GitHub contents API and does not check out the website repository.

## Inputs

| Input                | Required | Default | Description                                                                                                                     |
| -------------------- | -------- | ------- | ------------------------------------------------------------------------------------------------------------------------------- |
| `gh-app-client-id`   | Yes      |         | Client ID of the GitHub App installed on `citrusleaf/aerospike-websites`                                                        |
| `gh-app-private-key` | Yes      |         | Private key of the GitHub App installed on `citrusleaf/aerospike-websites`                                                      |
| `product`            | Yes      |         | Value of the stanza's `fullName` field, for example `Aerospike Go Client Library`                                               |
| `version`            | No       | `""`    | Released version, for example `v9.0.0` or `9.0.0`. Empty selects the newest major version with a release in the Go module proxy |

## Outputs

| Output           | Description                                                                 |
| ---------------- | --------------------------------------------------------------------------- |
| `changed`        | `true` when the major version set is newer than the major version on `main` |
| `major`          | Major version in the file after the update, for example `9`                 |
| `pr-url`         | URL of the pull request, empty when nothing changed                         |
| `previous-major` | Major version in the file on `main` before the update                       |

## Behavior

- `version` set: its major version is used. When it is newer than the major version on `main`, `https://proxy.golang.org/<module>/vM/@v/<version>.info` must return the version, or the step fails. The request also queues the version for indexing on pkg.go.dev.
- `version` empty: the action requests `<module>/vN+1/@latest`, `<module>/vN+2/@latest` and so on from the Go module proxy, and selects the last major version whose `@latest` is a `MAJOR.MINOR.PATCH` release. A major version with only pre-releases, such as `v10.0.0-beta.1`, is not selected.
- A major version equal to or older than the one on `main`, such as a `v7.x.y` maintenance release when `main` has `v8`: no branch or pull request is created.
- A pre-release `version`, such as `v9.0.0-rc.1`: the step fails. Callers triggered by a release skip pre-releases.
- A pull request already exists, open or closed, for branch `download-config-v/<product-slug>-v<major>`: the action reports its URL and creates nothing.
- The stanza is missing or appears more than once, `apiDocumentation` is not a `https://pkg.go.dev/<module>/vN` URL, one of the three fields does not contain `<module>/vN`, or another line of the stanza contains it: the step fails without opening a pull request.
- The Go module proxy returns a status other than 200, 404 or 410: the step fails.

The job summary has the diff of `download.config.js`.

## Pull Request

The pull request title is `Update <product> download page go get <module>/v<major>`, for example `Update Aerospike Go Client Library download page go get github.com/aerospike/aerospike-client-go/v9`. The body has a checklist for the deploy preview and the production page at `/download/<software>/<param>/`, built from the stanza's `param` and its product family's `software` value, for example `/download/client/go/`. The action does not merge the pull request.

## Prerequisites

The GitHub App needs `Contents: Read and write` and `Pull requests: Read and write` on `citrusleaf/aerospike-websites`. The token is limited to that repository and those permissions. The client ID is the `WEBSITE_DOWNLOADS_APP_CLIENT_ID` organization variable and the private key is the `WEBSITE_DOWNLOADS_APP_PRIVATE_KEY` organization secret in the `aerospike` organization. Callers pass them as in the example below and do not create them. A repository that the organization variable and secret are not shared with receives empty values, and the `Create GitHub App token` step fails.

## Example Usage

`aerospike/aerospike-client-go` runs the action when a release is published and on demand:

```yaml
name: Update website download page major version

on:
  release:
    types: [published]
  workflow_dispatch:
    inputs:
      version:
        description: Released version. Empty selects the newest major version in the Go module proxy
        required: false
        default: ""

permissions: {}

jobs:
  update-download-page:
    if: github.event_name != 'release' || !github.event.release.prerelease
    runs-on: ubuntu-latest
    steps:
      - uses: aerospike/shared-workflows/.github/actions/update-download-config-v@<sha> # vX.Y.Z
        with:
          gh-app-client-id: ${{ vars.WEBSITE_DOWNLOADS_APP_CLIENT_ID }}
          gh-app-private-key: ${{ secrets.WEBSITE_DOWNLOADS_APP_PRIVATE_KEY }}
          product: Aerospike Go Client Library
          version: ${{ github.event.release.tag_name || inputs.version }}
```

With `version` empty, a `schedule` trigger checks the Go module proxy for a newer major version without a release event.

## Running Tests

```bash
bats .github/actions/update-download-config-v/tests/
```
