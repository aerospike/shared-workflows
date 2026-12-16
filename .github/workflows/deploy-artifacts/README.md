# Upload to JFrog Artifactory Workflow

> **Note:** This workflow is used internally by [`reusable_artifacts-cicd.yaml`](../artifacts-cicd/README.md). Most consumers should use the orchestrator rather than calling this directly.

A reusable GitHub Actions workflow for uploading build artifacts to JFrog Artifactory. It automatically categorizes files by type, gathers companion files (signatures, POMs), and uploads them to the appropriate repositories with metadata properties.

## Supported artifact types

| Type                      | Repository                    | Companion files                          | Properties                                                                         |
| ------------------------- | ----------------------------- | ---------------------------------------- | ---------------------------------------------------------------------------------- |
| DEB                       | `{project}-deb-dev-local`     | `.asc`                                   | `version`, `package_name`, `deb.distribution`, `deb.component`, `deb.architecture` |
| RPM                       | `{project}-rpm-dev-local`     | `.asc`                                   | `version`, `package_name`, `rpm.distribution`, `rpm.component`, `rpm.architecture` |
| JAR                       | `{project}-maven-dev-local`   | `.pom`, `.module`, signatures, checksums | `version`, `group_id`, `package_name`                                              |
| NuGet (.nupkg/.snupkg)    | `{project}-nuget-dev-local`   | `.asc`                                   | `version`, `package_name`                                                          |
| npm (.tgz)                | `{project}-npm-dev-local`     | `.asc`                                   | `version`, `package_name`                                                          |
| PyPI (.whl/.tar.gz sdist) | `{project}-pypi-dev-local`    | `.asc`                                   | `version`, `package_name`, `pypi.name`, `pypi.version`                             |
| Go module (.zip)          | `{project}-go-dev-local`      | `.asc`                                   | `version`, `package_name`, `go.module`, `go.version`                               |
| Helm chart (.tgz)         | `{project}-helm-dev-local`    | `.prov`                                  | `version`, `package_name`, `helm.name`, `helm.version`                             |
| Rust crate (`.crate`)     | `{project}-generic-dev-local` | `.asc`                                   | `version`, `package_name`, `cargo.name`, `cargo.version`                           |
| Windows (.exe/.msi/.msix) | `{project}-generic-dev-local` | `.asc`                                   | `version`, `package_name` (same repo as generic)                                   |
| Generic (everything else) | `{project}-generic-dev-local` | `.asc`                                   | `version`, `package_name`                                                          |

All types also include `build.type` and `internal` properties when those inputs are set.

## Adding a new artifact type

The deploy pipeline uses a centralized type registry (`type_registry.sh`). To add a new type:

1. Call `register_type` in `type_registry.sh` with `--extension` (single `find -name` glob) or `--extensions` (comma-separated globs, e.g. `*.whl,*.tar.gz`), plus `--repo`, companions, etc.
2. Add `type` to `UPLOAD_ORDER` (before `generic`)
3. Add a `get_TYPE_props()` function in `type_registry.sh`
4. Add a `process_TYPE()` function in `package_utils.sh` (or reuse `process_generic`)
5. Add tests

**Simple types** (like DEB/RPM) with unique extensions need no custom upload function. The generic `upload_type()` dispatch handles them.

**Types with ambiguous extensions** (like npm and PyPI, which share `.tgz`/`.tar.gz` with generic tarballs) also need:

- A content-detection function (e.g., `is_npm_package`, `is_pypi_package`) in `type_detection.sh` (after `package_utils.sh` for shared helpers)
- A detector entry in the unified tarball content-detection block in `entrypoint.sh`'s `structure_build_artifacts()`
- The ambiguous extension added to `get_known_extensions()` if not already covered by `TYPE_EXTENSIONS`

**Types with custom path layouts** (JAR, NuGet, npm, PyPI, Go, Helm, crate, Windows, generic) define an `upload_TYPE_*` override in `entrypoint.sh` instead of using the generic dispatch.

## Inputs

| Input                              | Description                                                                                                                                                                                          | Required | Default                         |
| ---------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------------------------------- |
| `jf-project`                       | JFrog Artifactory project name                                                                                                                                                                       | Yes      | -                               |
| `jf-build-name`                    | JFrog build name                                                                                                                                                                                     | Yes      | -                               |
| `jf-build-id`                      | JFrog build ID for the overall build info                                                                                                                                                            | Yes      | -                               |
| `jf-metadata-build-id`             | Build ID prefix used to discover child build-infos for aggregation (searches for `<prefix>*.json`). When empty, child build-info aggregation is skipped and only the parent build-info is published. | No       | `""`                            |
| `version`                          | Version string for build info                                                                                                                                                                        | Yes      | -                               |
| `build-type`                       | Freeform label applied as `build.type` target-prop (e.g., release, nightly)                                                                                                                          | No       | `""`                            |
| `internal`                         | Mark artifacts as internal-only (`internal=true` target-prop)                                                                                                                                        | No       | `false`                         |
| `dry-run`                          | Show what would be uploaded without uploading                                                                                                                                                        | No       | `false`                         |
| `jar-group-id`                     | Maven group ID fallback for JAR artifacts                                                                                                                                                            | No       | `""`                            |
| `gh-artifact-name`                 | Name of the artifacts to download                                                                                                                                                                    | No       | `signed-artifacts`              |
| `gh-checkout-path`                 | Directory to checkout shared-workflows into                                                                                                                                                          | No       | `shared-workflows`              |
| `gh-retention-days`                | Retention days for the artifacts                                                                                                                                                                     | No       | `1`                             |
| `jf-url`                           | JFrog Artifactory URL                                                                                                                                                                                | No       | `https://artifact.aerospike.io` |
| `oidc-provider-name`               | OIDC provider name for authentication. Defaults to `gh-` and the caller's GitHub org, for example `gh-aerospike` or `gh-aerospike-dbaas`                                                             | No       | `gh-<github-org>`               |
| `oidc-audience`                    | OIDC audience for authentication. Defaults to the caller's GitHub org, for example `aerospike` or `aerospike-dbaas`                                                                                  | No       | `<github-org>`                  |
| `runs-on`                          | The runner to use                                                                                                                                                                                    | No       | `ubuntu-22.04`                  |
| `gh-upload-bundle-metadata`        | When true and `structured_build_artifacts/.maven-bundle-metadata.json` exists after deploy, upload it as a workflow artifact for downstream jobs (e.g. release bundle annotate).                     | No       | `true`                          |
| `gh-bundle-metadata-artifact-name` | GitHub artifact name for the uploaded `.maven-bundle-metadata.json`.                                                                                                                                 | No       | `bundle-metadata`               |
| `jf-bundle-name`                   | Release bundle that this version is released under. Required with `supersede`.                                                                                                                       | No       | `""`                            |
| `supersede`                        | Replace an earlier build of this version that holds its paths at DEV. Set it only on runs meant to rebuild a version. See [Rebuilding a version held at DEV](#rebuilding-a-version-held-at-dev).     | No       | `false`                         |
| `supersede-reason`                 | Written to the supersede record. Empty records `Rebuild of <version>`.                                                                                                                               | No       | `""`                            |
| `gh-workflows-ref`                 | Deprecated and ignored. Will be removed in a future release.                                                                                                                                         | No       | -                               |

## Outputs

| Output                          | Description                                                                                                                                                |
| ------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `jf-build-id`                   | The build ID used                                                                                                                                          |
| `bundle-metadata-artifact-name` | Artifact name to pass to `reusable_create-release-bundle` as `gh-bundle-metadata-artifact-name` when `bundle-metadata-available` is true; otherwise empty. |
| `bundle-metadata-available`     | `true` when Maven bundle metadata was uploaded as a GitHub artifact.                                                                                       |

## How it works

### 1. Structuring phase

Artifacts arrive in `build-artifacts/` as a flat collection from the sign stage. The structuring phase categorizes them by type and gathers companion files:

- Types with unique extensions (DEB, RPM, JAR, NuGet, `.whl`, Rust `.crate`, Windows `.exe`/`.msi`/`.msix`) are matched by extension
- `.crate` files are validated with `is_crate_package()` (Cargo.toml `[package]` name and version) before structuring; invalid archives are skipped
- Gzipped tarballs (`.tgz` and `.tar.gz`) and zip archives (`.zip`) are inspected with content-based detectors to distinguish npm packages, PyPI source distributions, Go modules, Helm charts (`.tgz` containing `Chart.yaml`), and generic archives
- Companion files (defined per type in `TYPE_COMPANIONS`) are automatically copied alongside their primary artifact
- `release-bundle-record.json`: see [Docker and OCI bundle metadata](#docker-and-oci-bundle-metadata)
- Generic catches everything not claimed by the above

### 2. Upload phase

Each type directory is uploaded to its respective repository with appropriate properties. The upload functions are driven by the type registry:

- Simple types (DEB, RPM) use the generic `upload_type()` dispatch which calls `get_TYPE_props()` and `get_TYPE_extra_flags()` by convention
- Types with custom path layouts (JAR, NuGet, npm, PyPI, Go, Helm, crate, win, generic) define `upload_TYPE_*` overrides in `entrypoint.sh`
- All uploads go through `jf_upload()` or `run jf rt upload` which adds standard flags (`--build-name`, `--build-number`, `--project`)

### 3. Build info

After uploads, build info is published with parent-child relationships linking metadata builds and artifact builds.

## Directory structure after structuring

### DEB

```text
deb/pool/
  jammy/{package-name}/{file}.deb
  jammy/{package-name}/{file}.deb.asc
  bookworm/{package-name}/{file}.deb
  bookworm/{package-name}/{file}.deb.asc
```

Codename is inferred from the filename (`ubuntu22.04` → `jammy`, `debian12` → `bookworm`, and so on). Distro-agnostic packages such as `aerospike-xdr-proxy-4.0.7.all.deb` have no token; set `DEB_DISTRIBUTIONS` or pass `--deb-distributions` with a comma-separated list of known Debian/Ubuntu codenames. Unknown names are rejected. Allowed: `bionic`, `bookworm`, `bullseye`, `focal`, `forky`, `jammy`, `noble`, `questing`, `resolute`, `sid`, `trixie`, `xenial`. Example: `jammy,noble,resolute,bookworm,trixie`. JFrog indexes the package for every listed distribution via `deb.distribution` and `--deb`. Filename tokens still win when present. The local pool path uses the first listed codename.

### RPM

```text
rpm/
  el9/x86_64/{file}.rpm
  el9/x86_64/{file}.rpm.asc
  amzn2023/aarch64/{file}.rpm
```

Dist tag is inferred from a dotted filename token (`el9`, `amzn2023`, and so on). Distro-agnostic packages such as `aerospike-xdr-proxy-4.0.8-1.noarch.rpm` have no token; set `RPM_DISTRIBUTIONS` or pass `--rpm-distributions` with a comma-separated list of known tags. Unknown names are rejected. Allowed: `amzn2`, `amzn2023`, `el7`, `el8`, `el9`, `el10`. Example: `el8,el9,amzn2023`. Filename tokens still win when present.

Unlike Debian, Artifactory does not index RPMs from a property. It builds YUM metadata from the folder tree at `yumRootDepth`, so a package is only installable from the `<dist>/<arch>/` folders it physically occupies; `rpm.distribution` is stored for search but drives nothing. A copy is therefore uploaded to every requested dist. `noarch` is not a folder a client can reach either, because repo configs resolve `baseurl=.../<dist>/$basearch/` and `$basearch` is always a concrete arch, so noarch packages fan out across `RPM_ARCHITECTURES` (`--rpm-architectures`, default `x86_64,aarch64`; allowed: `aarch64`, `armv7hl`, `i686`, `ppc64le`, `s390x`, `x86_64`). With `--rpm-distributions el8,el9,amzn2023`, a single `*-1.noarch.rpm` lands in six folders (`el8/x86_64`, `el8/aarch64`, `el9/x86_64`, …), each with its own `.asc` and each tagged `rpm.distribution=<its own dist>`. Artifactory deduplicates by checksum, so the copies cost one blob.

### JAR/Maven

```text
jar/
  com/example/project/{artifact}/{version}/{artifact}.jar
  com/example/project/{artifact}/{version}/{artifact}.pom
  com/example/project/{artifact}/{version}/{artifact}.module
  com/example/project/{artifact}/{version}/{artifact}.jar.asc
  com/example/project/{artifact}/{version}/{artifact}.pom.asc
  com/example/project/{artifact}/{version}/{artifact}.module.asc
  com/example/project/{artifact}/{version}/{artifact}.{jar,pom,module}.{md5,sha1}
```

### NuGet

```text
nupkg/
  {PackageName}.{Version}.nupkg
  {PackageName}.{Version}.nupkg.asc
  {PackageName}.{Version}.snupkg
```

### npm

```text
npm/
  {filename}.tgz
  {filename}.tgz.asc
```

### PyPI

`.whl` files are routed by extension. `.tar.gz` files are inspected for a root-level `PKG-INFO` to distinguish Python source distributions from generic tarballs (the same content-based detection pattern used for npm `.tgz` files).

```text
pypi/
  {filename}.whl
  {filename}.whl.asc
  {filename}.tar.gz
  {filename}.tar.gz.asc
```

### Go module

`.zip` files are inspected for Go module layout (`module@version/go.mod`). At upload time, the `.mod` file is extracted from the zip and a `.info` JSON is generated, following the [GOPROXY protocol](https://go.dev/ref/mod#goproxy-protocol).

```text
go/
  {filename}.zip
  {filename}.zip.asc
```

Uploaded to JFrog as:

```text
{project}-go-dev-local/
  {module}/@v/{version}.zip
  {module}/@v/{version}.zip.asc
  {module}/@v/{version}.mod
  {module}/@v/{version}.info
```

### Helm chart

`.tgz` files are inspected for a top-level `Chart.yaml` (with `apiVersion`, `name`, `version`) to distinguish packaged Helm charts from npm/generic tarballs. The chart's `.prov` provenance file (produced by the sign stage) is gathered as the companion instead of a `.asc`.

```text
helm/
  {chart}-{version}.tgz
  {chart}-{version}.tgz.prov
```

### Rust crate

`.crate` files are matched by extension and validated via `Cargo.toml` inside the archive (`is_crate_package`). Metadata (`cargo.name`, `cargo.version`) is read from the `[package]` section. Upload uses the same generic-repository layout as Windows and other generic artifacts (`{build-name}/{version}/{filename}`), not JFrog's Cargo registry path.

```text
crate/
  aerospike-3.0.0-alpha.1.crate
  aerospike-3.0.0-alpha.1.crate.asc
```

Uploaded to JFrog as:

```text
{project}-generic-dev-local/
  {build-name}/{version}/aerospike-3.0.0-alpha.1.crate
  {build-name}/{version}/aerospike-3.0.0-alpha.1.crate.asc
```

### Docker and OCI bundle metadata

A `release-bundle-record.json` in the artifacts root is written to `generic/docker/docker-images.json`. Each line is one tagged Docker or OCI image (`package_name`, `package_version`, `source_repository_key`). Digest versions (`sha256__` and `sha256:`) are omitted.

`container_destination` is an Artifactory property on the image. Set it before the release bundle is created. Detection copies it onto that image's line. One value is a string. Several values are a list of strings. A missing or blank property is left off the line, and publishing sends the image to Docker Hub.

| Value       | Destination                                |
| ----------- | ------------------------------------------ |
| `docker`    | Docker Hub, as `aerospike/<image>:<tag>`   |
| `quay`      | Quay, as `quay.io/aerospike/<image>:<tag>` |
| `openshift` | Quay, then a Red Hat check for OpenShift   |

`reusable_docker-build-deploy.yaml` accepts these names. Any other name fails that job before the property is set. The same field list is in the [detect-artifacts](../../actions/detect-artifacts/README.md#docker-bundle-metadata) action.

### Windows

`.exe`, `.msi`, and `.msix` files are matched by extension and uploaded to the generic repository.

```text
win/
  {filename}.exe
  {filename}.exe.asc
```

## File layout

```text
deploy-artifacts/
  entrypoint.sh          # Main script: arg parsing, upload functions, orchestration
  type_registry.sh       # Type config arrays + per-type props/flags functions
  type_detection.sh      # Content-based detection predicates (is_npm_package, is_crate_package, is_helm_chart, etc.)
  detect_types.sh        # Standalone detection entrypoint (used by the detect-artifacts action); writes
                         # structured_build_artifacts/.maven-bundle-metadata.json (Maven GAV scan)
  upload_utils.sh        # Shared helpers: jf_upload, upload_companions, discover_and_process, upload_type
  package_utils.sh       # Metadata extraction + process_* functions for structuring
  create-test-fixtures.sh
  tests/
    bats/                # Bats test files
    helpers/             # Test setup, command parsers, assertions
```

## Rebuilding a version held at DEV

A release bundle promoted to DEV protects its paths in the dev-local repositories, so a rebuild of the same version fails at upload with `The artifact <path> is protected by Release Bundle v2 <bundle>:<version>`. Set `supersede` and `jf-bundle-name` on the run that rebuilds the version:

```yaml
with:
  jf-bundle-name: my-app
  supersede: true
  supersede-reason: Rebuilt with the fix for CVE-2026-1234
```

When JFrog refuses an upload, the workflow:

- Removes the protecting version from DEV only if it is a version of `jf-bundle-name` named `<version>` or `<version>-<revision>`, its DEV promotion lists the refused path, and it is not at PREVIEW, INTERNAL or PROD. Otherwise it removes nothing and fails.
- Leaves that version's later promotions and its bundle alone. Promote the new bundle with `supersede` to replace it at TEST or STAGE.
- Stores a supersede record, without an attestation, in `release-evidence-local` under `evidence/supersede/<project>/<bundle>/<version>/DEV/`, and adds it to the run summary.
- Clears the failed attempt's build-info and uploads again, up to three attempts in all.

Without `supersede`, a rebuild of a version still at DEV fails, which catches a missed version bump. Once the rebuild uploads, the earlier version cannot return to DEV; it stays at its later stages and in its bundle.

## Permissions

Callers grant:

```yaml
permissions:
  contents: read
  id-token: write
```

The JFrog OIDC provider named by `oidc-provider-name` needs an identity mapping that grants the caller's repository deploy permission on the target repositories. With `supersede`, the identity also needs the `<project>-promotion` group from tf-artifactory, which grants the removal from DEV and the record write.
