#!/usr/bin/env bats

GIT_ROOT="$(git rev-parse --show-toplevel)"
WORKFLOW="$GIT_ROOT/.github/workflows/reusable_deploy-artifacts.yaml"

# Runs the Deploy Artifacts step the way a runner does, against stub scripts. ENTRYPOINT_FAILS is
# how many deploy attempts fail; SUPERSEDE_FAILS makes supersede-dev.sh fail.
setup() {
  CALLS="${BATS_TEST_TMPDIR}/calls.log"
  local checkout="${BATS_TEST_TMPDIR}/checkout" dir
  dir="${checkout}/.github/workflows/deploy-artifacts"
  mkdir -p "$dir" "${BATS_TEST_TMPDIR}/bin"
  : >"$CALLS"
  cat >"${dir}/entrypoint.sh" <<STUB
#!/usr/bin/env bash
echo "entrypoint \$*" >>"$CALLS"
n=\$(grep -c '^entrypoint' "$CALLS")
if ((n <= \${ENTRYPOINT_FAILS:-0})); then
  echo "The artifact r/p is protected by Release Bundle v2 my-app:1.2.3 and cannot be deleted directly."
  exit 1
fi
STUB
  cat >"${dir}/supersede-dev.sh" <<STUB
#!/usr/bin/env bash
echo "supersede-dev \$* log-has-refusal=\$(grep -c protected "\${@: -1}")" >>"$CALLS"
[[ -z \${SUPERSEDE_FAILS-} ]]
STUB
  cat >"${BATS_TEST_TMPDIR}/bin/jf" <<STUB
#!/usr/bin/env bash
echo "jf \$* project=\${JFROG_CLI_BUILD_PROJECT-}" >>"$CALLS"
STUB
  chmod +x "${dir}/entrypoint.sh" "${dir}/supersede-dev.sh" "${BATS_TEST_TMPDIR}/bin/jf"

  yq -r '.jobs.deploy.steps[] | select(.name == "Deploy Artifacts") | .run' "$WORKFLOW" |
    sed -e "s|\${{ inputs.gh-checkout-path }}|${checkout}|g" \
      -e 's/\${{ inputs.dry-run }}/false/g' \
      -e 's/\${{ inputs.internal }}/false/g' \
      -e 's/\${{ inputs.jar-group-id }}//g' \
      -e 's/\${{ inputs.build-type }}//g' \
      -e 's/\${{ inputs.jf-project }}/test/g' \
      -e 's/\${{ inputs.jf-build-name }}/my-build/g' \
      -e 's/\${{ inputs.version }}/1.2.3/g' \
      -e 's/\${{ inputs.jf-build-id }}/42-1/g' \
      -e 's/\${{ inputs.jf-metadata-build-id }}/42-1-metadata/g' >"${BATS_TEST_TMPDIR}/step.sh"
  if grep -F '${{' "${BATS_TEST_TMPDIR}/step.sh"; then
    echo "an expression in the step is not substituted"
    return 1
  fi

  export PATH="${BATS_TEST_TMPDIR}/bin:$PATH" RUNNER_TEMP="$BATS_TEST_TMPDIR" GITHUB_OUTPUT="${BATS_TEST_TMPDIR}/output"
  export INPUT_CHECKOUT_PATH="$checkout" INPUT_PROJECT=test INPUT_BUILD_NAME=my-build INPUT_BUILD_ID=42-1 INPUT_VERSION=1.2.3
  export INPUT_BUNDLE_NAME=my-app INPUT_SUPERSEDE=true INPUT_SUPERSEDE_REASON=""
  : >"$GITHUB_OUTPUT"
}

run_step() {
  run bash --noprofile --norc -eo pipefail "${BATS_TEST_TMPDIR}/step.sh"
}

@test "the step env leaves the entrypoint's argument variables unset" {
  run yq -r '.jobs.deploy.steps[] | select(.name == "Deploy Artifacts") | .env | keys | .[]' "$WORKFLOW"
  [ "$status" -eq 0 ]
  [[ $output == *INPUT_PROJECT* ]]
  for name in PROJECT BUILD_NAME VERSION BUILD_NUMBER METADATA_BUILD_NUMBER; do
    [[ $'\n'"$output"$'\n' != *$'\n'"$name"$'\n'* ]]
  done
}

@test "without supersede, a refused upload fails the step" {
  INPUT_SUPERSEDE=false ENTRYPOINT_FAILS=1 run_step
  [ "$status" -eq 1 ]
  [ "$(grep -c . "$CALLS")" -eq 1 ]
  [ ! -s "$GITHUB_OUTPUT" ]
}

@test "supersede requires jf-bundle-name" {
  INPUT_BUNDLE_NAME="" run_step
  [ "$status" -eq 1 ]
  [[ $output == *"supersede requires jf-bundle-name"* ]]
  [ ! -s "$CALLS" ]
}

@test "after a refusal, replaces the earlier build, clears the partial build-info and deploys again" {
  ENTRYPOINT_FAILS=1 INPUT_SUPERSEDE_REASON="CVE fix" run_step
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = "entrypoint test my-build 1.2.3 42-1 42-1-metadata
supersede-dev --bundle-name my-app --version 1.2.3 --project test --reason CVE fix --build my-build/42-1 --log ${BATS_TEST_TMPDIR}/deploy.log log-has-refusal=1
jf rt build-clean my-build 42-1-artifacts project=test
entrypoint test my-build 1.2.3 42-1 42-1-metadata" ]
  grep -Fxq 'jf-build-id=42-1' "$GITHUB_OUTPUT"
}

@test "stops without deploying again when supersede-dev refuses" {
  ENTRYPOINT_FAILS=1 SUPERSEDE_FAILS=1 run_step
  [ "$status" -eq 1 ]
  [ "$(grep -c '^entrypoint' "$CALLS")" -eq 1 ]
  run grep -c '^jf' "$CALLS"
  [ "$output" -eq 0 ]
}

@test "gives up after three deploy attempts" {
  ENTRYPOINT_FAILS=3 run_step
  [ "$status" -eq 1 ]
  [ "$(grep -c '^entrypoint' "$CALLS")" -eq 3 ]
  [ "$(grep -c '^supersede-dev' "$CALLS")" -eq 2 ]
  [ ! -s "$GITHUB_OUTPUT" ]
}
