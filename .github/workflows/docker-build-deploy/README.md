# Reusable Docker Build, Publish & Attest

This workflow builds, optionally attests, and publishes an OCI image to JFrog Artifactory.

## Usage

```yaml
jobs:
  build-docker-deploy:
    uses: aerospike/shared-workflows/.github/workflows/reusable_docker-build-deploy.yaml@<sha>
    with:
      jf-project: database
      image-name: test-image
      app-version: ${{ needs.extract-version.outputs.version }}
      context: .
      file: Dockerfile
      jf-build-name: test-build-container
```

## Inputs

### Required

- `app-version` (string, required): Version of the application (e.g., `1.2.3`)
- `image-name` (string, required): Docker image name (repository component, without registry). Used to construct the full image path (e.g., `test-image` becomes `artifact.aerospike.io/database-docker-dev-local/test-image:tag`)
- `jf-project` (string, required): JFrog project key

### Optional / defaults

- `app-name` (string, optional): Human-readable application name for OCI labels (defaults to `image-name`). Can differ from `image-name` for display purposes (e.g., `image-name="aerospike-server-enterprise"`, `app-name="Aerospike Server Enterprise"`)
- `attest` (boolean, default `true`): Generate SLSA build-provenance attestation
- `build-args-json` (string, default `{}`): JSON object of build-args passed to docker build (e.g., `{"VERSION":"7.0.0","BUILD_DATE":"2024-01-15T10:30:00Z","SOURCE_VERSION":"abc123"}`)
- `certification-component-id` (string, default empty): Artifactory property `certification_component_id` on the immutable tag. One id from connect.redhat.com. Several ids fail the job. Unset leaves the property off the image. See [Container destination](#container-destination).
- `container-destination` (string, default empty): Comma-separated Artifactory property `container_destination` on the immutable tag. Unset leaves the property off the image. See [Container destination](#container-destination).
- `context` (string, default `.`): Docker build context directory
- `file` (string, default `Dockerfile`): Path to Dockerfile (relative to context)
- `gh-checkout-submodules` (string, default `false`): Submodules to check out into the build context, passed to `actions/checkout` `submodules` (`false`, `true`, or `recursive`). The checkout uses the calling repo's `GITHUB_TOKEN`, which reads public submodules but not private submodules in other repositories
- `gh-context-artifacts-json` (string, optional): JSON array of same-run GitHub artifacts to place inside the build context before the image build, e.g. `[{"name":"signed-artifacts","dest":"artifacts"}]`. See [Delivering artifacts into the build context](#delivering-artifacts-into-the-build-context)
- `jf-build-name` (string, optional): Build name for JFrog build-info (defaults to workflow name)
- `jf-build-number` (string, optional): Build number for JFrog build-info (defaults to `github.run_number`). Set it to a value the caller knows in advance, such as the image version, so other repos can reference the build-info as `<jf-build-name>:<jf-build-number>` without looking up the run number. Only `A-Z`, `a-z`, `0-9`, `_`, `.` and `-` are allowed, because the release bundle splits `<jf-build-name>:<jf-build-number>` on `:` and joins it back as `name/number`
- `jf-registry` (string, optional): Deprecated and will be removed. The run fails unless it equals `{jf-registry-base}/{jf-project}{repo-scope}`
- `jf-registry-base` (string, default `artifact.aerospike.io`): Registry hostname (no repo path) for the push, the BuildKit pull, and `jf-go-repo`
- `jf-url` (string, default `https://artifact.aerospike.io`): Base JFrog Artifactory URL
- `jfrog-token-secret` (boolean, default `true`): Mount the JFrog OIDC token as the `jfrog_token` build secret. Set `false` when the Dockerfile doesn't read it. The run fails if it is `false` and `jf-go-repo` is set. See [Build Secrets](#build-secrets)
- `labels-json` (string, default `{}`): JSON object of image labels (e.g., `{"com.aerospike.version":"7.0.0","com.aerospike.release":"stable","maintainer":"Aerospike"}`)
- `no-cache` (boolean, default `false`): Build every layer without reading the build cache (pass-through to docker/build-push-action). See [Multi-arch build and caching](#multi-arch-build-and-caching)
- `oidc-audience` (string, default `<github-org>`, for example `aerospike` or `aerospike-dbaas`): OIDC audience value for token
- `oidc-provider-name` (string, default `gh-<github-org>`, for example `gh-aerospike` or `gh-aerospike-dbaas`): JFrog OIDC provider name
- `platforms` (string, default `linux/amd64,linux/arm64`): Comma-separated target platforms for buildx
- `provenance` (string, default `mode=max`): BuildKit provenance setting (`''`, `'false'`, or `'mode=max'`)
- `push` (boolean, default `true`): Whether to push the image
- `repo-scope` (string, default `-docker-dev-local`): Repository suffix appended to jf-project (e.g., `-docker-preview-public-local`)
- `sbom` (boolean, default `true`): Enable SBOM generation (pass-through to docker/build-push-action)
- `jf-go-repo` (string, optional): JFrog Go repository name for GOPROXY (e.g., `platforms-go-virtual`). When set, a `goproxy` build secret is injected with the authenticated URL. Typically a virtual repo (aggregates private locals + public remote cache), but can be any Go repo type.
- `versions-override` (string, optional): Override the tags generated by the workflow (other than the immutable tag which is always generated). Format: comma separated list of versions (e.g., `"tag1,tag2,tag3"`). If not provided, the tags generated (for app version `3.2.1`) would be `3.2.1_20251202T021054Z, 3.2.1`. Setting this value to `"dev"` would cause the tags to be `3.2.1_20251202T021054Z, dev`. Only the tag portion is settable in this way. App name, repository scope, and app version are calculated.

### Secrets

- `build-secrets-json` (string, optional): JSON object of additional build secrets (e.g., `{"my_secret": "value"}`). Each entry is available in the Dockerfile via `RUN --mount=type=secret,id=my_secret`.

## Outputs

- `digest`: Multi-platform manifest-list (index) digest
- `image-ref`: Primary tag with `@digest`
- `tags`: Comma separated list of tags used
- `immutable-tag`: Immutable tag (registry/image:version_timestamp)
- `jf-build-name`: JFrog build-info name (`jf-build-name` input, or the workflow name)
- `jf-build-id`: JFrog build-info build number (`jf-build-number` input, or `github.run_number`)

On a dry run (`push: false`), `digest` and `image-ref` are empty; `tags`, `immutable-tag`, `jf-build-name` and `jf-build-id` are still computed, but no build-info record is published.

To put the image in a release bundle, pass the build-info outputs to `reusable_create-release-bundle.yaml`. The part after `:` is the build number, not the image version:

```yaml
bundle:
  needs: [build-docker-deploy]
  uses: aerospike/shared-workflows/.github/workflows/reusable_create-release-bundle.yaml@<sha>
  with:
    jf-build-names: ${{ needs.build-docker-deploy.outputs.jf-build-name }}:${{ needs.build-docker-deploy.outputs.jf-build-id }}
    version: ${{ needs.extract-version.outputs.version }}
    # ...
```

## Container destination

`container-destination` sets the Artifactory property `container_destination` on the immutable tag after the manifest is published and before build-info is published. `reusable_create-release-bundle.yaml` then snapshots that property onto the image in the release bundle record.

Leave `container-destination` unset and the workflow does not call `jf rt set-props`. Publishing then sends the image to Docker Hub. The input is also skipped when `push` is false, because the tag is not in Artifactory.

One name is one property value. Several names are comma-separated.

| Value       | Destination                                |
| ----------- | ------------------------------------------ |
| `docker`    | Docker Hub, as `aerospike/<image>:<tag>`   |
| `quay`      | Quay, as `quay.io/aerospike/<image>:<tag>` |
| `openshift` | Quay, then a Red Hat check for OpenShift   |

Any other name, including `ghcr`, `gitlab`, `ecr`, `googlear`, `openstack`, `kollacr`, and `redhatocp`, fails the job before the property is set.

`certification-component-id` stores the caller's Red Hat component id on the same tag, in the same `jf rt set-props` call. The build does not create the id. An empty input does not set `certification_component_id`. Several ids fail the job. One image has one component id.

```yaml
with:
  container-destination: openshift
  certification-component-id: <id from connect.redhat.com/component/view/{id}/images>
```

## Multi-arch build and caching

The workflow builds each requested platform **natively**: a setup step parses `platforms` into a matrix, and each platform builds on its own runner:

- `linux/amd64` on `ubuntu-24.04`
- `linux/arm64` on `ubuntu-24.04-arm`

QEMU emulation is used only for a platform that has no native runner.

Each leg pushes its image **by digest**; a final merge step assembles one multi-platform manifest index (`docker buildx imagetools create`) and applies the tags.

Per-leg digest artifacts are named from the image name, the JFrog `build name`, and the `app version`, then the `platform`.
So two calls in one run that share an image name **do not tag each other's manifests**.

The merge step fails when the number of downloaded digest files is not the number of platforms for that call.

The Actions cache scope uses the same key, so those calls do not share a layer cache either. A single-platform build still produces a manifest index.

The outputs and the single build-info record are produced by the merge step.

Each leg and the merge step mint their own short-lived OIDC token immediately before pushing, so total build time does not have to fit inside one token's lifetime.

Two independent caching levers reduce repeat work:

1. **Base-image pull-through (primary).** Point your `FROM` lines at the JFrog virtual for your project rather than the public registry, so base layers are fetched from upstream once and then served from JFrog:

   ```dockerfile
   # instead of:  FROM ubuntu:24.04@sha256:...
   FROM artifact.aerospike.io/<jf-project>-docker-virtual/library/ubuntu:24.04@sha256:...
   # gcr.io/distroless/...  ->  artifact.aerospike.io/<jf-project>-docker-virtual/distroless/...
   ```

   Keep the `@sha256:` digest pins. The virtuals (Docker Hub, RedHat, Quay, ghcr.io, gcr.io, registry.k8s.io, public.ecr.aws, mcr.microsoft.com) are provided per project; your repo's OIDC grant must include read + cache-deploy on the public-mirror remotes for the first uncached pull to succeed (this is granted by the standard per-repo OIDC mapping; see OIDC below).

   The workflow pulls the BuildKit builder image from `<jf-registry-base>/<jf-project>-docker-virtual/moby/buildkit:buildx-stable-1` after the Artifactory login, so creating the builder uses the same cache. Artifactory serves those images under the virtual's repository path (`<project>-docker-virtual/library/ubuntu`, `<project>-docker-virtual/rockylinux`).

2. **Build-step cache (secondary).** The workflow uses the GitHub Actions cache (`type=gha`, `mode=max`) so unchanged builder-stage layers are reused on warm runs. Nothing is written to JFrog. It is best-effort: the per-repo GHA cache quota is finite, so on large matrices a miss simply rebuilds.

   A cached `RUN` layer is reused while its instruction and the layers below it are unchanged. A step such as `dnf update -y` on a digest-pinned base image therefore keeps the packages from the first build. Set `no-cache: true` to rebuild every layer on each run.

## OIDC

Authenticate with the org-scoped provider (defaults: `oidc-audience: <github-org>` and `oidc-provider-name: gh-<github-org>`, where `<github-org>` is the calling repository's GitHub org). Your repo needs a per-repo OIDC mapping in tf-artifactory granting write to the target project's dev locals plus read + cache-deploy on the public-mirror remotes (the standard consumer mapping). Without the cache-deploy grant, base-image pull-through (lever 1) cannot populate the cache on the first pull.

## Tag Generation

The workflow automatically generates tags based on the `app-version` input:

1. **Immutable tag** (always generated): `{registry}/{image-name}:{app-version}_{timestamp}` (e.g., `artifact.aerospike.io/database-docker-dev-local/test-image:7.0.0_20251202T021054Z`)
2. **Version tag** (when `versions-override` is not provided): `{registry}/{image-name}:{app-version}` (e.g., `artifact.aerospike.io/database-docker-dev-local/test-image:7.0.0`)
3. **Custom tags** (when `versions-override` is provided): Only the immutable tag plus the override tags are generated (e.g., with `versions-override: "dev"`, for app version `7.0.0`, the tag portions would be `7.0.0_20251202T021054Z, dev`).

The registry is `{jf-registry-base}/{jf-project}{repo-scope}`.

## Delivering artifacts into the build context

An image that ships an artifact built earlier in the same run needs those bytes inside the Docker
build context. `COPY` cannot read outside the context, the context is sealed at this workflow's own
checkout, and a job invoked with `uses:` cannot declare `steps:`, so a caller cannot place them
itself.

`gh-context-artifacts-json` names same-run GitHub artifacts and where each should land:

```yaml
jobs:
  artifacts:
    # ... a job that ends by uploading an artifact named "signed-artifacts"

  container:
    needs: [artifacts]
    uses: aerospike/shared-workflows/.github/workflows/reusable_docker-build-deploy.yaml@<sha>
    with:
      jf-project: connect
      image-name: my-app
      app-version: ${{ needs.version.outputs.version }}
      gh-context-artifacts-json: |
        [{"name": "signed-artifacts", "dest": "artifacts"}]
```

The Dockerfile then copies from the destination path:

```dockerfile
COPY artifacts/ /opt/my-app/lib/
```

Each `dest` is relative to the build context root, must not already exist, and must not escape the
context. Names and destinations are rejected rather than sanitised, and the run fails naming the
entry when an artifact is missing, holds no regular files, or contains anything that is not a
regular file. There is no silent empty directory: an unset `COPY` argument expands to `COPY  /dest`,
which copies the whole context into a directory and exits 0, so delivery fails loudly instead.

Limits of this input:

- **Bytes from a different run.** Published artifacts are reachable over the network from inside the
  build, which is how [aerospike-tools.docker](https://github.com/aerospike/aerospike-tools.docker/blob/master/Dockerfile#L26)
  and [aerospike-server.docker](https://github.com/aerospike/aerospike-server.docker/blob/master/scripts/deb/install.sh#L49-L50)
  install a released package: take the URL as a build arg, fetch it, verify a pinned checksum. For
  authenticated fetches from Artifactory, use the `jfrog_token` build secret (see
  [Build Secrets](#build-secrets)).
- **Verify what it delivers.** Integrity is the caller's. Verify signatures or checksums in the job
  that produces the artifact, before the image build consumes it.
- **Vouch for delivered bytes in the attestation.** The SLSA build-provenance attestation covers the
  build process and git revision, not the provenance of artifacts injected this way.

Artifact access is scoped to the **run**, not to the caller's `permissions:` block. Same-run artifact
traffic uses the runtime token that every job receives, which is why this needs no `actions:` scope.

## Build Secrets

The workflow mounts the JFrog OIDC token as the `jfrog_token` build secret unless `jfrog-token-secret` is `false`. Set it to `false` when the Dockerfile doesn't read the token, so no RUN step can. The token is provided **only** as a secret mount: there is no `JFROG_TOKEN` build-arg. Build-args persist in image history and provenance, so the token is never passed that way.

### Using the JFrog token secret

```dockerfile
RUN --mount=type=secret,id=jfrog_token \
    TOKEN=$(cat /run/secrets/jfrog_token) \
    curl -H "Authorization: Bearer $TOKEN" https://artifact.aerospike.io/...
```

Secrets mounted via `--mount=type=secret` are never persisted in image layers or visible in `docker history`. Do not read a secret into a variable that is then written into the image, and do not `COPY` or `ADD` a secret-derived file into any layer: the build-step cache (see Multi-arch build and caching) caches intermediate stages, so anything materialized into a layer is captured there.

### Private Go modules via GOPROXY

Set `jf-go-repo` to automatically construct an authenticated GOPROXY URL as a build secret. The URL contains the JFrog OIDC token, so the run fails if `jf-go-repo` is set and `jfrog-token-secret` is `false`:

```yaml
jobs:
  build:
    uses: aerospike/shared-workflows/.github/workflows/reusable_docker-build-deploy.yaml@<sha>
    with:
      jf-project: platforms
      image-name: my-go-service
      app-version: 1.0.0
      jf-go-repo: platforms-go-virtual
```

Then in the Dockerfile:

```dockerfile
RUN --mount=type=secret,id=goproxy \
    GOPROXY=$(cat /run/secrets/goproxy) \
    GONOSUMCHECK=github.com/Aerospike-DBaaS/* \
    go mod download
```

### Custom build secrets

Pass arbitrary secrets via the `build-secrets-json` workflow secret:

```yaml
jobs:
  build:
    uses: aerospike/shared-workflows/.github/workflows/reusable_docker-build-deploy.yaml@<sha>
    with:
      jf-project: database
      image-name: test-image
      app-version: 1.0.0
    secrets:
      build-secrets-json: '{"npm_token": "${{ secrets.NPM_TOKEN }}"}'
```

```dockerfile
RUN --mount=type=secret,id=npm_token \
    NPM_TOKEN=$(cat /run/secrets/npm_token) \
    npm install
```

Pass secrets only through `build-secrets-json`, never through `build-args-json`. With `provenance: mode=max` (the default), every build-arg value is recorded in the signed provenance attestation published alongside the image, and that attestation is world-readable for preview-public and public repos. `build-args-json` is for non-secret values only.

## Notes

- The workflow automatically handles `v` prefix in version strings (e.g., `v1.2.3` becomes `1.2.3`)
- OCI tags forbid the `+` character, but SemVer uses it for build metadata (e.g., `1.2.3+build-123`). The workflow replaces `+` with `-` in tags (`1.2.3+build-123` becomes `1.2.3-build-123`); the original version is preserved in the image's OCI labels.
- OCI labels are automatically generated with image metadata (title, version, created, revision, source, url)
- User-provided labels (via `labels-json`) override OCI labels when keys conflict
