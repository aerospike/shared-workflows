#!/usr/bin/env bats

GIT_ROOT="$(git rev-parse --show-toplevel)"
CHECKER="$GIT_ROOT/.github/workflows/lib/check_reusable_workflow_permissions.sh"
WORKFLOWS_DIR="$GIT_ROOT/.github/workflows"

setup_file() {
  chmod +x "$CHECKER"
}

@test "reusable workflow permission checker passes on repository workflows" {
  run "$CHECKER" "$WORKFLOWS_DIR"
  [ "$status" -eq 0 ]
  [[ "$output" == *"All reusable workflow permission scopes are valid."* ]]
}

@test "create-release-bundle and deploy-artifacts jobs request no actions permission" {
  local wf granted
  for wf in reusable_create-release-bundle.yaml reusable_deploy-artifacts.yaml; do
    granted="$(yq -r '.jobs[].permissions.actions // ""' "$WORKFLOWS_DIR/$wf" | tr -d '\n')"
    [ -z "$granted" ] || { echo "$wf: actions: $granted"; return 1; }
  done
}

@test "checker rejects workflow-scoped actions permissions in a synthetic workflow" {
  tmpdir="$(mktemp -d)"
  trap 'rm -rf "$tmpdir"' RETURN
  cat >"$tmpdir/reusable_bad-example.yaml" <<'YAML'
name: Bad Example
on:
  workflow_call:
permissions:
  contents: read
  id-token: write
  actions: read
jobs:
  example:
    runs-on: ubuntu-22.04
    steps:
      - run: echo bad
YAML
  run "$CHECKER" "$tmpdir"
  [ "$status" -ne 0 ]
  [[ "$output" == *"workflow-level permission 'actions'"* ]]
}
