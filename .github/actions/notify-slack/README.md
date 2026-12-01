# Notify Slack

Build a Block Kit container alert and send it via [`send-slack`](../send-slack/).

Use this action when you want a consistent Aerospike Slack alert layout with a typed icon/title/subtitle shell and caller-supplied detail blocks. Per-type values (`block_id`, icon URL/alt text, collapsible flags) live in `MESSAGE_TYPE_CONFIG` inside `prep_blockkit.py` and are substituted into `templates/container.json`.

## Prerequisites

- Set `SLACK_BOT_TOKEN` in the step or job `env:` for a live post.
- Provide a Slack channel ID (`C…`).

## Message types

| `message-type` | Use case                           |
| -------------- | ---------------------------------- |
| `info`         | Information-only notice            |
| `fail`         | Failure alert                      |
| `success`      | Success with optional detail/links |
| `blocked`      | Blocked or denied action           |
| `warning`      | Warning (collapsible container)    |

## Inputs

| Input              | Required | Default               | Description                                                |
| ------------------ | -------- | --------------------- | ---------------------------------------------------------- |
| `message-type`     | Yes      | -                     | `info`, `fail`, `success`, `blocked`, or `warning`         |
| `title`            | Yes      | -                     | Container title                                            |
| `subtitle`         | Yes      | -                     | Container subtitle                                         |
| `slack-channel-id` | Yes      | -                     | Slack channel ID                                           |
| `child-blocks`     | No       | `[]`                  | JSON array of Block Kit blocks inserted into the container |
| `fallback-text`    | No       | `{title}: {subtitle}` | `chat.postMessage` `text` fallback                         |
| `dry-run`          | No       | `false`               | Print payload without HTTP POST                            |

## Outputs

| Output             | Description                                     |
| ------------------ | ----------------------------------------------- |
| `payload-json-b64` | Rendered Block Kit payload (empty when skipped) |

Send runs only when a payload was built and either `dry-run=true` or `SLACK_BOT_TOKEN` is set. Otherwise a notice is logged and the send step is skipped.

## Skip behavior

Non-fatal skips:

- Empty `slack-channel-id` → no payload built, send step skipped
- Payload built but live post requested without `SLACK_BOT_TOKEN` → notice logged, send step skipped

Hard failures (from `send-slack` when invoked):

- Invalid `child-blocks` JSON during prep
- Slack API error on live post

## Example usage

```yaml
steps:
  - name: Notify Slack
    uses: aerospike/shared-workflows/.github/actions/notify-slack@<sha> # vX.Y.Z
    env:
      SLACK_BOT_TOKEN: ${{ secrets.SLACK_BOT_TOKEN }}
    with:
      message-type: fail
      title: CI failed
      subtitle: ${{ github.repository }}
      slack-channel-id: ${{ vars.SLACK_CHANNEL_ID }}
      child-blocks: |
        [
          {
            "type": "section",
            "fields": [
              { "type": "mrkdwn", "text": "*Repository*\n`${{ github.repository }}`" },
              { "type": "mrkdwn", "text": "*Run*\n<${{ github.server_url }}/${{ github.repository }}/actions/runs/${{ github.run_id }}|View workflow>" }
            ]
          }
        ]
```

## Reusable workflow

```yaml
notify-failure:
  needs: build
  if: failure()
  uses: aerospike/shared-workflows/.github/workflows/reusable_notify-slack.yaml@<sha> # vX.Y.Z
  with:
    message-type: fail
    title: CI failed
    subtitle: ${{ github.repository }}
    slack-channel-id: ${{ vars.SLACK_CHANNEL_ID }}
    child-blocks: |
      [
        {
          "type": "section",
          "text": {
            "type": "mrkdwn",
            "text": "<${{ github.server_url }}/${{ github.repository }}/actions/runs/${{ github.run_id }}|View workflow>"
          }
        }
      ]
  secrets:
    slack-bot-token: ${{ secrets.SLACK_BOT_TOKEN }}
```

The reusable workflow checks out `shared-workflows` (sparse: `notify-slack` and `send-slack`). Callers pass the bot token as the `slack-bot-token` secret. Without it, the workflow logs a notice and skips the post.

See also:

- [Consumer docs](../../workflows/docs/notify-slack.md)
- [`example_notify-slack.yaml`](../../workflows/example_notify-slack.yaml): dry-run matrix for all five message types
- [`test_notify-slack-integration.yaml`](../../workflows/test_notify-slack-integration.yaml): optional live post to `#test` or another channel given at dispatch

## Tests

```bash
python3 -m unittest discover .github/actions/notify-slack/tests
bats .github/actions/notify-slack/tests/test_prep_blockkit.bats
```
