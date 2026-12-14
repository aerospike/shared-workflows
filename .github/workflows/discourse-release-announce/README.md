# Discourse release announcement

Post one topic to [Releases (Server, Client & Tools)](https://discuss.aerospike.com/c/announcements/releases-server-client/152) (category id 152).

Setup for the bot user, the API key, and a dry run without that key is in [INSTRUCTIONS.md](INSTRUCTIONS.md).

Wording comes from the release procedure (Confluence page 2539651303). Pass `product` as a catalog key such as `tools`, `java-client`, or `connect-trino`. The key selects the title and the body link, and those two phrases are not always the same. A C client title says `C Client` and the body says `C client`. Many titles include `Release` while the link says `version`.

`Connect for Trino` and `connect-trino` are the same key. That topic matches the one already on the forum, [Connect for Trino 4.8.0](https://discuss.aerospike.com/t/aerospike-connect-for-trino-4-8-0-october-21-2026/13145):

|       | Text                                                                                                                                                              |
| ----- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Title | `Aerospike Connect for Trino 4.8.0 (October 21, 2026)`                                                                                                            |
| Body  | `[Aerospike Connect for Trino version 4.8.0](https://aerospike.com/docs/connectors/trino/release-notes/#connect-for-trino-480) was released on October 21, 2026.` |

A name that is not a key still posts. The title is `Aerospike <product> <version> (Month D, YYYY)` and the link is `Aerospike <product> version <version>`. The log says the name is not a catalog key. `title` and `link-text` replace either phrase.

Dates follow the procedure examples: `September 27, 2021`. The day is not zero-padded, and there is no comma after the month. The procedure's template note says `Month, DD, YYYY`. The examples do not, so the examples win. The date is the day the software shipped, which is often earlier than the day the topic is created.

Pass the release-notes URL in. It is not one pattern across products:

- Docs anchors, such as `https://aerospike.com/docs/connectors/trino/release-notes/#connect-for-trino-480` and `https://aerospike.com/docs/database/tools/release-notes#tools-1320`
- GitHub release tags, such as `https://github.com/aerospike/aerospike-client-java/releases/tag/7.2.4`

## Database hotfix

`product: database-hotfix` (also `hotfix` or `database-hot-fix`) builds the hotfix post from the procedure, not the onebox posts that are already on the forum. `version` is a comma-separated list. `release-notes-url` is one https URL per version, in that same order, separated by spaces or commas. The script pairs them, then sorts by version. The title lists versions low to high. The body is one paragraph per version, high to low:

`[Aerospike Database 8.1.0.1](https://aerospike.com/docs/database/release/8-1-0-1/) was released on September 15, 2025. This minor release contains bug fixes. This release is recommended for any cluster running a 8.1.0.X version.`

The train is the version with the last dotted component replaced by `X`. The procedure says `a 8.1.0.X`, and so does this script. One code sample on the page writes `7.0.0.x`; the script uses uppercase `X`. The first code sample also inserts the word `version`. The instruction and the plain example do not, so the script leaves it out.

## Internal only

These keys are marked Internal Only on the procedure page: `backup-cli`, `go-backup-library`, `blob-finder`, `python-native`, `expressions-dsl-java`, `spring-data-starters`, and `uda`. A dry run prints the topic and a warning. A live post stops unless `allow-internal` is true.

## Where the catalog differs from the page

- Document API Go and Python body cells say `(C#)`. The catalog uses `(Go)` and `(Python)`, which is what those title cells say.
- Python (async) client has a body example and no title example. The title repeats that body phrase plus the date.
- Kubernetes CLI and initContainer have body examples and no title examples. The title repeats the body phrase plus the date.
- Spring Data Aerospike Starters says `was release`. The script writes `was released`.
- Helm chart titles use `&`. The page source shows `&amp;` because Confluence escaped the ampersand.
- Database Enterprise, FIPS, and Community posts share the `database` or `database-hotfix` wording. The edition is the URL you pass. `database-community` is the older Community Edition title from the titles table.

## Running it without a Discourse account

Discourse always attributes a topic to a user. The token does not replace that user. It lets GitHub post as one shared bot, so nobody needs a personal forum login.

1. Create a Discourse user whose name is the byline you want on the forum, for example `release-announcement`.
2. Give that user permission to create topics in Releases (Server, Client & Tools). The people who post there today are moderators. The bot needs that same create permission, or Discourse returns 403.
3. In Discourse admin, create an API key for that **single user**. Scope it to **Topics → write** (`posts#create`). Copy the key once; Discourse will not show it again.
4. Store the key as a GitHub Actions **organization secret** named `DISCOURSE_API_KEY`. Grant it to the repositories that should be allowed to announce.
5. Store the bot username as an organization **variable** named `DISCOURSE_API_USERNAME`. Set the value to `release-announcement`. The username is not a secret.

Use a single-user key. A global "all users" key can post as any account, including an admin, and should not sit in CI.

Anyone who can run the workflow can publish. They do not get the key, and they do not log into Discourse. The topic's author is the bot.

GitHub will not let the reusable workflow read a secret that lives only on `aerospike/shared-workflows` when another repository calls it. Callers pass the organization secret with `secrets: inherit`. The organization secret has to be granted to the calling repository.

### Who can press the button

`example_discourse-release-announce.yaml` is a manual form (`workflow_dispatch`). Dry-run is checked by default. Clear it to publish.

GitHub only shows **Run workflow** to people with write access on the repository that contains that file. Write access on public `shared-workflows` is a smaller set than the whole company. To let anyone in the company run it:

- Keep `reusable_discourse-release-announce.yaml` in `shared-workflows`.
- Put the manual workflow in a private repository.
- Give the company team write access there.
- Grant that private repository the `DISCOURSE_API_KEY` organization secret.
- Point its `uses:` line at the pinned shared-workflows file, and pass `secrets: inherit`.

A person who can edit a workflow in a repository that holds the secret can also read the secret. The single-user, topics-write scope limits what a leaked key can do. For a human check before publish, add a GitHub Environment with required reviewers on the `announce` job inside the reusable workflow. That environment is created in each calling repository, so add it only when you want that gate.

## Caller

```yaml
jobs:
  announce:
    uses: aerospike/shared-workflows/.github/workflows/reusable_discourse-release-announce.yaml@<sha>
    with:
      product: connect-trino
      version: 4.8.1
      release-date: 2026-11-08
      release-notes-url: https://aerospike.com/docs/connectors/trino/release-notes/#connect-for-trino-481
      api-username: ${{ vars.DISCOURSE_API_USERNAME }}
    secrets: inherit
```

`release-date: 2026-11-08` is written as `November 8, 2026`.

The workflow checks Discourse for the same title before it posts. A second run leaves the existing topic in place (`if-exists: skip`). It also sends a stable `external_id`, so two runs that pass the search at the same time still produce one topic.

## Inputs

| Input               | Required | Default                           | Purpose                                                                                    |
| ------------------- | -------- | --------------------------------- | ------------------------------------------------------------------------------------------ |
| `product`           | yes      |                                   | Catalog key, such as `tools` or `connect-trino`. A freeform name uses the generic wording. |
| `version`           | yes      |                                   | `4.8.1` or `v3.1.0`, copied as given. For `database-hotfix`, a comma-separated list.       |
| `release-date`      | yes      |                                   | `YYYY-MM-DD`                                                                               |
| `release-notes-url` | yes      |                                   | `https` URL. For a hotfix, one URL per version, same order, separated by spaces or commas. |
| `dry-run`           | no       | `false`                           | Print the topic and do not post. The manual form defaults this to `true`.                  |
| `allow-internal`    | no       | `false`                           | Post a product marked Internal Only.                                                       |
| `api-username`      | no       | `DISCOURSE_API_USERNAME` variable | Bot user that owns the API key                                                             |
| `if-exists`         | no       | `skip`                            | `skip` or `fail` when the title is already in the category                                 |
| `link-text`         | no       | catalog phrase                    | Body link text. Ignored for a hotfix.                                                      |
| `title`             | no       | catalog phrase                    | Title override                                                                             |
| `category-id`       | no       | `152`                             | Discourse category                                                                         |

Secret: `DISCOURSE_API_KEY`. A dry run does not need it.

Outputs: `topic-url`, `topic-id`, and `action` (`created`, `skipped`, or `dry-run`).

## Files

| File                                            | Role                                           |
| ----------------------------------------------- | ---------------------------------------------- |
| `reusable_discourse-release-announce.yaml`      | `workflow_call` entry point                    |
| `example_discourse-release-announce.yaml`       | Manual form                                    |
| `test_discourse-release-announce.yaml`          | Runs the offline tests on pull request         |
| `discourse-release-announce/entrypoint.sh`      | Script the workflow runs                       |
| `discourse-release-announce/announce.py`        | Builds the topic and calls Discourse           |
| `discourse-release-announce/products.py`        | Title and body phrases from the procedure page |
| `discourse-release-announce/test-entrypoint.sh` | Offline tests (curl is mocked)                 |

```bash
bash .github/workflows/discourse-release-announce/test-entrypoint.sh
```

Preview a real duplicate check without posting:

```bash
DRY_RUN=true \
PRODUCT="connect-trino" \
VERSION="4.8.0" \
RELEASE_DATE="2026-10-21" \
RELEASE_NOTES_URL="https://aerospike.com/docs/connectors/trino/release-notes/#connect-for-trino-480" \
bash .github/workflows/discourse-release-announce/entrypoint.sh
```

That title is already on the forum, so the script should report the existing topic and exit 0.
