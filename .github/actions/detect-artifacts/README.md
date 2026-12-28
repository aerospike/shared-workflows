# Detect artifact types

Runs [`detect_types.sh`](../../workflows/deploy-artifacts/detect_types.sh): content-based detection for ambiguous archives (npm tarballs, PyPI sdists, Go module zips, Helm charts) plus structured passes for PyPI wheels, NuGet packages, Maven POMs, and Docker bundle metadata, and writes `structured_build_artifacts/` plus a manifest, matching the deploy entrypoint’s detection phase. After scanning, it writes **`.maven-bundle-metadata.json`** (unique Maven GAV count, multi-package flag, aggregator presence, flatten heuristics) under the same structured directory. JFrog/build metadata is not required because detection only inspects file contents and copies into the structured tree.

## Prerequisites

- Merged build tree on disk (for example from [`collect-build-artifacts`](../collect-build-artifacts) or a `download-artifact` step with the same layout).
- No shared-workflows checkout. The action runs `detect_types.sh` from its own repository at the ref in `uses:`. Set `script-path` only to run a different copy.

Runner tools used by detectors: `jq`, `tar`, `unzip`, `xmllint` (for Maven POM detection). Typical GitHub-hosted Ubuntu images include these.

## Inputs

| Input           | Required | Default           | Description                                                                         |
| --------------- | -------- | ----------------- | ----------------------------------------------------------------------------------- |
| `script-path`   | No       | _(empty)_         | Path to `detect_types.sh`. Empty runs the copy in this action's repository and ref. |
| `artifacts-dir` | No       | `build-artifacts` | Root directory to scan                                                              |
| `working-dir`   | No       | _(empty)_         | If set, `--working-dir` for the script                                              |

## Outputs

| Output                     | Description                                                                                                                                                                                       |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `structured-artifacts-dir` | Relative path to `structured_build_artifacts/` (per-type subdirs and copied files). If `working-dir` is set, this path is rooted under that directory (e.g. `my-job/structured_build_artifacts`). |
| `manifest-path`            | Relative path to the TSV manifest (`.manifest`): one row per primary artifact with columns `path` and `type`. Companion files are gathered on disk but not listed here.                           |
| `bundle-metadata-path`     | Relative path to `.maven-bundle-metadata.json` (see table below).                                                                                                                                 |

### Fields in `.maven-bundle-metadata.json`

| Property                   | Description                                                                                                   |
| -------------------------- | ------------------------------------------------------------------------------------------------------------- |
| `is_multi_package`         | `true` when the tree has more than one distinct Maven GAV (multi-artifact release).                           |
| `maven_module_count`       | Number of unique Maven `(groupId, artifactId, version)` coordinates found in scanned POMs.                    |
| `maven_aggregator_present` | `true` if any scanned POM is a reactor root (`packaging` `pom` with `<modules>`).                             |
| `is_flattened`             | `true` if any POM looks flattened (flatten-plugin marker and/or resolved, no-`${}` consumer-style heuristic). |

After detection, `.maven-bundle-metadata.json` can be passed to [create-release-bundle](../create-release-bundle/README.md) as `bundle-metadata-path` so those fields are set on the release bundle version (`jf release-bundle-annotate`).

### Docker bundle metadata

When `release-bundle-record.json` is in the artifacts root, detection writes `generic/docker/docker-images.json` under `structured-artifacts-dir`. Each line is one tagged Docker or OCI image and has `package_name`, `package_version`, and `source_repository_key`. Digest versions (`sha256__` and `sha256:`) are omitted.

`container_destination` is an Artifactory property on that image. Set it before the release bundle is created. The release bundle record keeps the property, and detection copies it onto the image's line.

- One value is written as a string.
- Several values are written as a list of strings.
- A missing or blank value is left off the line. Publishing then sends the image to Docker Hub.

Set one or more of these names:

| Value       | Destination                                |
| ----------- | ------------------------------------------ |
| `docker`    | Docker Hub, as `aerospike/<image>:<tag>`   |
| `quay`      | Quay, as `quay.io/aerospike/<image>:<tag>` |
| `openshift` | Quay, then a Red Hat check for OpenShift   |

`reusable_docker-build-deploy.yaml` accepts these names. Any other name fails that job before the property is set. Detection copies the value stored on the image.

Leave the property unset for Docker Hub. Set `docker` when that destination should be named on the line. A line with `quay` and `openshift` looks like this:

```text
{"package_name":"aerospike-server","package_version":"8.1.0.0","source_repository_key":"database-docker-dev-local","container_destination":["quay","openshift"]}
```

## Example (after collect, before release bundle)

```yaml
steps:
  - uses: actions/download-artifact@v4
    with:
      name: build-artifacts
      path: build-artifacts
  - id: detect-artifacts
    uses: aerospike/shared-workflows/.github/actions/detect-artifacts@v3
  - name: Detected artifacts
    run: |
      echo "Structured dir: ${{ steps.detect-artifacts.outputs.structured-artifacts-dir }}"
      echo "Manifest: ${{ steps.detect-artifacts.outputs.manifest-path }}"
      echo "Bundle metadata: ${{ steps.detect-artifacts.outputs.bundle-metadata-path }}"
```

See [`reusable_artifacts-cicd.yaml`](../../workflows/reusable_artifacts-cicd.yaml) for an integrated job between matrix collect and sign.
