# Shared Workflows – Standard CI/CD

These orchestrated workflows handle the full lifecycle with good defaults: you provide a build script and configuration, they handle the rest. This is the simpler of two approaches; if you need to insert custom steps between pipeline stages or otherwise need finer-grained control, see [CICD-composable.md](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/docs/CICD-composable.md).

---

## High-level flow

```mermaid
sequenceDiagram
    participant YW as Your Workflow
    participant CICD as Artifacts CI/CD
    participant DBD as Docker Build & Deploy
    participant RB as Release Bundle
    participant JF as JFrog
    YW->>CICD: build, sign, deploy
    CICD->>JF: artifacts
    YW->>DBD: build, push
    DBD->>JF: images
    YW->>RB: bundle builds
    RB->>JF: release bundle
```

The architecture follows an ecosystem-specific build & sign pattern, where artifacts are built and secured according to their type (DEB/RPM with GPG, Docker with attestations), then unified at the release bundle step.

### Artifact Pipeline (DEB, RPM, Generic files)

1. **Artifacts CICD** → compile/build, sign, deploy your project and produce artifacts

### Docker Pipeline (Container images)

1. **Docker Build & Deploy** → build, attest (SLSA provenance), and publish OCI images

### Unified Release

**Create Release Bundle** → combine artifacts and/or docker builds into a single distributable release bundle

## Workflow permissions

Caller workflows need at least:

```yaml
permissions:
  contents: read
  id-token: write
```

Deploy can upload optional Maven bundle metadata (`.maven-bundle-metadata.json`) for release-bundle annotation, and `reusable_create-release-bundle.yaml` downloads it.

## Concurrency and path filters

Every call runs the full build, sign, and deploy sequence. Add a `concurrency` block to the caller workflow so a new push to a pull request cancels the run it replaces:

```yaml
concurrency:
  group: ${{ github.workflow }}-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: true
```

Pull request runs share one group per pull request. Push, tag, and `workflow_dispatch` runs each get their own group from `github.run_id`. Do not group every event by `github.ref`: by default a concurrency group holds at most one pending run and cancels the older one when another is queued, so commits pushed to `main` while a run is in progress would not be built or deployed. See [Control the concurrency of workflows and jobs](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency).

`paths-ignore` on the `pull_request` trigger skips runs for changes that cannot affect the artifacts, such as documentation. If the workflow is a required status check, a run skipped by a path filter leaves the check pending and blocks the merge ([workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#onpushpull_requestpull_request_targetpathspaths-ignore)). For a required workflow, decide in a first job whether relevant paths changed, run the pipeline job only when they did, and make an `if: always()` result job the required check. [test_artifacts-cicd.yaml](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/test_artifacts-cicd.yaml) uses this pattern.

## Standard Workflows for your project

- `reusable_artifacts-cicd.yaml`: **Artifacts pipeline** (build → sign → deploy). [README](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/artifacts-cicd/README.md)
- `reusable_docker-build-deploy.yaml`: **Docker pipeline** (container images with SLSA attestations). [README](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/docker-build-deploy/README.md)
- `reusable_create-release-bundle.yaml`: **Release bundles** (combines artifact + docker outputs). [README](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/create-release-bundle/README.md)

The lower-level workflows (`reusable_execute-build.yaml`, `reusable_sign-artifacts.yaml`, `reusable_deploy-artifacts.yaml`) are the building blocks used internally by the orchestrators. They're also available directly if you're following the composable approach.

### Artifacts CI/CD

This orchestrates the full build → sign → deploy lifecycle internally.

```yaml
permissions:
  contents: read
  id-token: write

jobs:
  ci:
    uses: aerospike/shared-workflows/.github/workflows/reusable_artifacts-cicd.yaml@<sha> # vX.Y.Z
    with:
      oidc-provider-name: gh-aerospike
      oidc-audience: aerospike
      jf-project: my-project
      jf-build-name: my-app
      version: 1.2.3
      gh-artifact-directory: dist
      build-script: |
        make build

      # Optional:
      build-type: release # Freeform label, applied as build.type target-prop on all artifacts
      internal: false # Set true to mark artifacts as internal-only (promotion control)
      jar-group-id: com.aerospike # Maven group ID fallback for JAR artifacts

      # Java/Maven setup (optional):
      setup-java: true
      java-version: "21" # Default: 21
      java-distribution: temurin # Default: temurin
      java-cache: maven # Default: maven

      # Python setup (optional):
      setup-python: true
      python-version: "3.12" # Default: 3.12

      # Dotnet setup (optional):
      setup-dotnet: true
      dotnet-version: "8.0" # Default: 8.0
    secrets:
      gpg-private-key: ${{ secrets.GPG_SECRET_KEY }}
      gpg-public-key: ${{ secrets.GPG_PUBLIC_KEY }}
      gpg-key-pass: ${{ secrets.GPG_PASS }}

      # SSL.com eSigner, only when the build produces .nupkg files:
      # es-username: ${{ secrets.ES_USERNAME }}
      # es-password: ${{ secrets.ES_PASSWORD }}
      # credential_id: ${{ secrets.CREDENTIAL_ID }}
      # es-totp_secret: ${{ secrets.ES_TOTP_SECRET }}
```

Notes:

- `reusable_artifacts-cicd.yaml` generates a unique parent `jf-build-id` internally (`GITHUB_RUN_ID-GITHUB_RUN_ATTEMPT`) and uses a distinct metadata build-id (`{jf-build-id}-buildinfo`) for the build-info produced during the build.
- Signing is always enabled. Pass the GPG secrets, plus the SSL.com eSigner secrets when the build produces `.nupkg` files, and the Apple or Windows signing secrets when those stages are enabled (see below). Pass each secret by name instead of using `secrets: inherit`, so the call site lists every credential the pipeline receives.
- All artifacts get `version` and `package_name` target-props automatically. DEB/RPM also get distribution and architecture. Use `build-type` and `internal` for additional categorization.
- **Mac signing** is optional. Set `sign-mac: true` and provide `mac-signing-identity` plus the Apple secrets to enable Apple code signing, package signing (productsign), and notarization for `.pkg`, `.dmg`, and Mach-O binaries. Mac signing runs before GPG signing in the pipeline. See [sign-mac-artifacts README](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/sign-mac-artifacts/README.md) for secret setup.
- **Windows signing** is optional. Set `sign-windows: true` and provide the SSL.com eSigner secrets to enable Authenticode signing of `.exe`, `.msi`, and `.msix` files. Windows signing runs after Mac signing and before GPG signing. See [sign-win-artifacts README](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/sign-win-artifacts/README.md) for secret setup.
- **Java/Maven:** Set `setup-java: true` to have Java installed before your build script runs. Optionally set `java-version` (default `"21"`), `java-distribution` (default `temurin`), and `java-cache` (default `maven`). Matrix entries can override all four fields per build.
- **JAR artifacts:** Use `jar-group-id` to provide a Maven group ID fallback when the JAR metadata doesn't include one.
- **Python/PyPI:** Set `setup-python: true` to install Python and the `build` package before your build script runs. Optionally set `python-version` (default `"3.12"`). The deploy stage auto-detects `.whl` and `.tar.gz` sdist files and routes them to the appropriate PyPI repository. Matrix entries can override `setup-python` and `python-version` per build.
- **Go modules:** The deploy stage auto-detects Go module `.zip` archives (those containing `module@version/go.mod`) and routes them to the Go repository. At upload time, it extracts the `.mod` file and generates a `.info` JSON following the [GOPROXY protocol](https://go.dev/ref/mod#goproxy-protocol). No special setup inputs are needed. Your build script should produce a Go module zip with the standard `module@version/` prefix layout.
- **Helm charts:** Set `setup-helm: true` (and optionally `helm-version`, default `latest`) to install the Helm CLI before the build script runs. Matrix entries can override per build. The deploy stage auto-detects packaged Helm chart `.tgz` files (those containing `<chart>/Chart.yaml` with `apiVersion`, `name`, and `version`) and routes them to the project's classic Helm repository (`{project}-helm-dev-local`). Build script runs `helm package`; deploy ingests the resulting `.tgz`. JFrog auto-generates `index.yaml` from uploaded charts, so consumers `helm repo add` the repo URL and `helm install` from it. Signing is automatic: `sign-artifacts` produces a helm-native `.prov` (GPG-clearsigned Chart.yaml plus the chart's sha256) for every chart, and the `.prov` rides alongside the chart through deploy. Build scripts should use plain `helm package` (no `--sign`). See [artifacts-cicd README](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/artifacts-cicd/README.md) for the full Helm section including chart-testing pointers.
- **NuGet:** The deploy stage auto-detects `.nupkg` and `.snupkg` packages (validated via the embedded `.nuspec`) and routes them to the project's NuGet repository (`{project}-nuget-dev-local`). NuGet packages are signed with SSL.com eSigner rather than GPG; set `nuget-environment` to choose the eSigner signing environment (default `PROD`). No special setup input is required.
- **npm:** The deploy stage content-detects npm package tarballs (`.tgz` or `.tar.gz` containing a `package.json`) and routes them to the project's npm repository (`{project}-npm-dev-local`). No special setup input is required.
- **Windows executables:** `.exe`, `.msi`, and `.msix` files are detected by extension and routed to the project's generic repository (`{project}-generic-dev-local`). Enable Authenticode signing for them with `sign-windows` (see Windows signing below).

### Mac signing (optional)

To sign and notarize macOS artifacts (.pkg, .dmg, Mach-O binaries), add the `sign-mac` inputs:

```yaml
jobs:
  ci:
    uses: aerospike/shared-workflows/.github/workflows/reusable_artifacts-cicd.yaml@<sha> # vX.Y.Z
    with:
      oidc-provider-name: gh-aerospike
      oidc-audience: aerospike
      jf-project: my-project
      jf-build-name: my-app
      version: 1.2.3
      gh-artifact-directory: dist
      build-script: make build

      # Mac signing
      sign-mac: true
      mac-signing-identity: "Developer ID Application: Aerospike, Inc. (22224RFU67)"
      mac-installer-identity: "Developer ID Installer: Aerospike, Inc. (22224RFU67)"
      mac-artifact-glob: "*.pkg" # Only sign .pkg files; other artifacts pass through
      mac-notarize: true # Default: true
      mac-runs-on: macos-15 # Default: macos-15
    secrets:
      gpg-private-key: ${{ secrets.GPG_SECRET_KEY }}
      gpg-public-key: ${{ secrets.GPG_PUBLIC_KEY }}
      gpg-key-pass: ${{ secrets.GPG_PASS }}
      apple-application-cert: ${{ secrets.APPLE_APPLICATION_CERT }}
      apple-id: ${{ secrets.APPLE_ID }}
      apple-installer-cert: ${{ secrets.APPLE_INSTALLER_CERT }}
      apple-cert-password: ${{ secrets.APPLE_CERT_PASSWORD }}
      apple-notarization-password: ${{ secrets.APPLE_NOTARIZATION_PASSWORD }}
      apple-team-id: ${{ secrets.APPLE_TEAM_ID }}
```

The pipeline runs platform signing before GPG signing: `collect -> sign-mac -> sign-windows -> sign (GPG) -> deploy`. Apple and Authenticode signing modify files in place, while GPG creates detached `.asc` signatures. Running Mac and Windows signing first ensures the GPG signatures match the final file contents.

Signing uses these secrets, set at org or repo level: `APPLE_APPLICATION_CERT`, `APPLE_ID`, `APPLE_INSTALLER_CERT`, `APPLE_NOTARIZATION_PASSWORD` and `APPLE_TEAM_ID`, plus `APPLE_CERT_PASSWORD` when the `.p12` is encrypted. See the [sign-mac-artifacts README](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/sign-mac-artifacts/README.md) for setup instructions.

### Windows signing (optional)

To Authenticode-sign Windows executables (.exe, .msi, .msix) via SSL.com eSigner, add the `sign-windows` inputs:

```yaml
jobs:
  ci:
    uses: aerospike/shared-workflows/.github/workflows/reusable_artifacts-cicd.yaml@<sha> # vX.Y.Z
    with:
      oidc-provider-name: gh-aerospike
      oidc-audience: aerospike
      jf-project: my-project
      jf-build-name: my-app
      version: 1.2.3
      gh-artifact-directory: dist
      build-script: make build-windows

      # Windows signing
      sign-windows: true
      win-artifact-glob: "*.exe,*.msi,*.msix" # Default: **/*
      win-signing-identity: "My Product Inc." # Optional display name for installers
      win-runs-on: windows-2025 # Default: windows-2025
    secrets:
      gpg-private-key: ${{ secrets.GPG_SECRET_KEY }}
      gpg-public-key: ${{ secrets.GPG_PUBLIC_KEY }}
      gpg-key-pass: ${{ secrets.GPG_PASS }}
      es_ov_username: ${{ secrets.ES_OV_USERNAME }}
      es_ov_password: ${{ secrets.ES_OV_PASSWORD }}
      es_ov_credential_id: ${{ secrets.ES_OV_CREDENTIAL_ID }}
      es_ov_totp_secret: ${{ secrets.ES_OV_TOTP_SECRET }}
```

Windows signing runs after Mac signing and before GPG signing (`collect -> sign-mac -> sign-windows -> sign -> deploy`), so the signed executables flow through to deploy and any later GPG `.asc` signatures match the signed bytes. Signing uses SSL.com CodeSignTool with an OV certificate.

Required secrets (set at org or repo level): `ES_OV_USERNAME`, `ES_OV_PASSWORD`, `ES_OV_CREDENTIAL_ID`, `ES_OV_TOTP_SECRET`. These are SSL.com eSigner account credentials. See the [sign-win-artifacts README](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/sign-win-artifacts/README.md) for setup instructions.

### Build-info

The orchestrator publishes JFrog build-info records that trace artifacts back to the environment and commit that produced them. You don't need to manage this directly, but understanding the structure helps when inspecting builds in JFrog or debugging deployment issues.

Each pipeline run produces a tree of build-info records:

```text
my-app / 1234567-1                                (parent)
├── my-app / 1234567-1-buildinfo-el9-x86_64        (metadata child)
├── my-app / 1234567-1-buildinfo-jammy-x86_64      (metadata child)
└── my-app / 1234567-1-artifacts                    (artifact child)
```

The suffixes after `buildinfo-` vary by build type. The orchestrator uses `-{distro}-{arch}` for its matrix, but composable callers may use any unique suffix (e.g., `-npm`, `-dotnet`, `-java`). The only requirement is that all metadata children share the same prefix so the deploy stage can discover them.

**Metadata children** are published during the build stage, one per matrix variant (or per build job in a non-matrix pipeline). They capture the CI environment variables and git commit/branch on the worker that ran the build. They contain no artifact references, because artifacts are uploaded later by the deploy job on a separate runner.

**The artifact child** is published during the deploy stage. Each artifact uploaded to JFrog is tagged with this build number, linking the files to the build.

**The parent** is assembled at the end of the deploy stage. The deploy entrypoint discovers all metadata children, appends them along with the artifact child, then publishes the parent as a single record: these artifacts, from these environments, at this commit.

Release bundles reference the parent build-info by name and version, providing a complete chain of custody from source to distributable.

### Simple matrix builds (optional)

Use `matrix-json` to run a constrained matrix while keeping the rest of the workflow simple. Each matrix job publishes its own build-info and artifacts, then the workflow aggregates build-info and merges artifacts before signing/deploying.

`matrix-json` must conform to `https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/docs/artifacts-cicd-matrix.schema.json`.

Use matrix fields for values the workflow already expects (`runs-on`, `distro`, `arch`). Use `build-env` only for extra variables your script needs. Use `\;` for literal semicolons.

Matrix entries can override these per-build settings:

- `working-directory`
- `gh-artifact-directory`
- `build-script`
- `build-script-path`
- `build-env`
- `setup-dotnet`
- `dotnet-version`
- `setup-java`
- `java-version`
- `java-distribution`
- `java-cache`
- `setup-python`
- `python-version`
- `setup-helm`
- `helm-version`

Precedence is always: **matrix entry override → workflow input defaults**.

```yaml
jobs:
  ci:
    uses: aerospike/shared-workflows/.github/workflows/reusable_artifacts-cicd.yaml@<sha> # vX.Y.Z
    with:
      oidc-provider-name: gh-aerospike
      oidc-audience: aerospike
      jf-project: my-project
      jf-build-name: my-app
      version: 1.2.3
      gh-artifact-directory: dist
      build-script: |
        make build
      matrix-json: >-
        {"include":[
          {"runs-on":"ubuntu-22.04","distro":"jammy","arch":"x86_64"},
          {"runs-on":"ubuntu-22.04","distro":"noble","arch":"x86_64"}
        ]}
    secrets:
      gpg-private-key: ${{ secrets.GPG_SECRET_KEY }}
      gpg-public-key: ${{ secrets.GPG_PUBLIC_KEY }}
      gpg-key-pass: ${{ secrets.GPG_PASS }}
```

#### Dotnet matrix entry example

```yaml
matrix-json: >-
  {"include":[
    {
      "runs-on":"ubuntu-22.04",
      "working-directory":"src/dotnet",
      "gh-artifact-directory":"src/dotnet/artifacts",
      "build-script":"./scripts/build-dotnet.sh",
      "build-env":"DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1",
      "setup-dotnet":true,
      "dotnet-version":"8.0.x"
    }
  ]}
```

#### Java/Maven matrix entry example

```yaml
matrix-json: >-
  {"include":[
    {
      "runs-on":"ubuntu-22.04",
      "distro":"jammy",
      "arch":"x86_64",
      "build-script":"mvn -B package",
      "gh-artifact-directory":"target",
      "setup-java":true,
      "java-version":"17",
      "java-distribution":"temurin",
      "java-cache":"maven"
    }
  ]}
```

#### Python/PyPI matrix entry example

```yaml
matrix-json: >-
  {"include":[
    {
      "runs-on":"ubuntu-22.04",
      "working-directory":"src/python",
      "gh-artifact-directory":"src/python/dist",
      "build-script":"python -m build",
      "setup-python":true,
      "python-version":"3.12"
    }
  ]}
```

#### Go module example

Go modules are source-only zip archives. Since Go has no built-in packaging command like `npm pack` or `python -m build`, the build script creates the zip manually with the required `module@version/` prefix:

```yaml
jobs:
  ci:
    uses: aerospike/shared-workflows/.github/workflows/reusable_artifacts-cicd.yaml@<sha> # vX.Y.Z
    with:
      oidc-provider-name: gh-aerospike
      oidc-audience: aerospike
      jf-project: my-project
      jf-build-name: my-gomod
      version: 1.2.3
      gh-artifact-directory: dist
      build-env: VERSION=1.2.3
      build-script: |
        read -r _ MODULE < go.mod
        TMP=$(mktemp -d)
        mkdir -p "$TMP/$MODULE@v$VERSION" dist
        cp go.mod *.go "$TMP/$MODULE@v$VERSION/"
        (cd "$TMP" && zip -qr "$OLDPWD/dist/hello-v$VERSION.zip" .)
        rm -rf "$TMP"
    secrets:
      gpg-private-key: ${{ secrets.GPG_SECRET_KEY }}
      gpg-public-key: ${{ secrets.GPG_PUBLIC_KEY }}
      gpg-key-pass: ${{ secrets.GPG_PASS }}
```

#### Helm chart example

Helm charts use `helm package` in the build script. The sign stage automatically produces the `.prov` provenance signature, and the deploy stage auto-detects the resulting `.tgz` + `.prov` and publishes them to the project's Helm repository:

```yaml
jobs:
  ci:
    uses: aerospike/shared-workflows/.github/workflows/reusable_artifacts-cicd.yaml@<sha> # vX.Y.Z
    with:
      oidc-provider-name: gh-aerospike
      oidc-audience: aerospike
      jf-project: my-project
      jf-build-name: my-chart
      version: 1.2.3
      gh-artifact-directory: dist
      build-env: VERSION=1.2.3
      build-script: |
        mkdir -p dist
        helm package charts/my-chart \
          --version "$VERSION" --app-version "$VERSION" \
          -d dist
      setup-helm: true
      # helm-version: "v3.16.4" # optional, defaults to latest
    secrets:
      gpg-private-key: ${{ secrets.GPG_SECRET_KEY }}
      gpg-public-key: ${{ secrets.GPG_PUBLIC_KEY }}
      gpg-key-pass: ${{ secrets.GPG_PASS }}
```

`setup-helm: true` installs the Helm CLI via [azure/setup-helm](https://github.com/Azure/setup-helm) (SHA-pinned in the orchestrator) before the build script runs. The version defaults to `latest`; pin with `helm-version`. Matrix entries can set `setup-helm` and `helm-version` per build, mirroring the `setup-python`/`setup-java` pattern.

For chart linting and unit tests in PRs, run [chart-testing (`ct`)](https://github.com/helm/chart-testing) via the [helm/chart-testing-action](https://github.com/helm/chart-testing-action) as a separate workflow gated on `pull_request`. See [aerospike/helm-aerospike-vector-search](https://github.com/aerospike/helm-aerospike-vector-search) for a working `lint.yaml` and `.ct.yaml` you can copy.

## Full examples

- [example_artifacts-cicd.yaml](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/example_artifacts-cicd.yaml): drop-in orchestrated pipeline with multi-ecosystem matrix (C, .NET, npm, Java, Python, Go, Helm)
- [example_win-signing.yaml](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/example_win-signing.yaml): orchestrated pipeline with Windows Authenticode signing
- [example_expanded-integration.yaml](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/example_expanded-integration.yaml): exhaustive multi-ecosystem integration showcase

---

## Troubleshooting tips

- **Deploy fails on "Upload Maven bundle metadata"** → check the step log: either no `.maven-bundle-metadata.json` was produced, or structuring failed earlier in the job.
- **Create-release-bundle fails on "Download Maven bundle metadata artifact"** → confirm deploy actually uploaded it (its `bundle-metadata-available` output is `true`) and that `gh-bundle-metadata-artifact-name` matches deploy's `bundle-metadata-artifact-name` output.
- **Deploy fails (auth)** → confirm GitHub→JFrog **OIDC** trust/policy is configured and that the workflow's identity has deploy permission to the target project/repo. (example mistakes often around wrong audience or incorrect token permissions)
- **Docker push fails** → check that `jf-project` and `repo-scope` name an existing Docker repository (the registry is `{jf-registry-base}/{jf-project}{repo-scope}`), then verify JFrog permissions and OIDC authentication.
- **Bundle issues** → see the troubleshooting section in [Release Bundles](https://github.com/aerospike/shared-workflows/blob/main/.github/workflows/docs/release-bundles.md#troubleshooting).

---
