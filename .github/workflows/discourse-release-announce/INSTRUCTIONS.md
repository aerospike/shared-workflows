# Announce a release on Discourse

This is how to use the workflow. It posts one topic to [Releases (Server, Client & Tools)](https://discuss.aerospike.com/c/announcements/releases-server-client/152).

You do not need a Discourse API key to see the topic. You do need one to publish it from GitHub. There is no substitute for that key inside the workflow.

## Tools 14.0.0

| Field         | Value                                                                 |
| ------------- | --------------------------------------------------------------------- |
| Product       | `tools`                                                               |
| Version       | `14.0.0`                                                              |
| Release date  | `2025-12-10`                                                          |
| Release notes | `https://aerospike.com/docs/database/tools/release-notes/#tools-1400` |

Leave dry-run on. Leave the API username empty. Do not check allow-internal. Tools is a public product.

The workflow writes:

|       | Text                                                                                                                                       |
| ----- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| Title | `Aerospike Tools Release 14.0.0 (December 10, 2025)`                                                                                       |
| Body  | `[Aerospike Tools version 14.0.0](https://aerospike.com/docs/database/tools/release-notes/#tools-1400) was released on December 10, 2025.` |

A dry run on December 11, 2026 searched the forum and did not find that title.

## Preview without a key

From this folder:

```bash
DRY_RUN=true \
PRODUCT=tools \
VERSION=14.0.0 \
RELEASE_DATE=2025-12-10 \
RELEASE_NOTES_URL='https://aerospike.com/docs/database/tools/release-notes/#tools-1400' \
bash .github/workflows/discourse-release-announce/entrypoint.sh
```

Dry-run prints the title and body, checks whether that title is already in the category, and does not post. No `DISCOURSE_API_KEY` and no Discourse login are required. On the GitHub form, dry-run is checked by default, and the workflow is allowed to start when the secret is missing.

Clearing dry-run without the key fails before any topic is created.

## Publishing when you do not have the key

Two ways to get the topic onto the forum:

1. Paste the title and body yourself. Open the category, choose New Topic, and use the text from the dry run. That uses your own Discourse account. It is the same procedure the workflow replaces.
2. Wait for the shared bot key, then run the workflow with dry-run cleared. You still never see the key. An admin creates it once and stores it in GitHub.

The bot setup requires a Discourse admin. If you do not see **Admin** on <https://discuss.aerospike.com>, you cannot create the key. Ask an admin to do these steps and to paste the key into GitHub themselves. Discourse shows the key only once.

1. Open <https://discuss.aerospike.com/admin/users/list/bots> (Admin → Users → **Bots**). Choose **New bot**, then **General-purpose bot**. This kind of account cannot log in and does not ask for an email.
   - Name: `Release announcements`
   - Username: `release-announcement`
   - Leave **Trust level** at the default, usually **1: Basic**. Do not set it to **4: Leader**. Trust level does not grant permission to create topics in Releases (Server, Client & Tools).
   - Leave **Interactive** off. Do not make it an admin.
   - Turn on **Generate API key**. Set the scope to **Granular** and check **topics / write**. Leave the optional `topic_id` box empty. Do not choose Global or Read-only.
   - Choose **Create bot** and copy the key from that screen. Discourse will not show it again.
2. Let `release-announcement` create topics in Releases (Server, Client & Tools). The Security tab takes a group, not a username. Do not remove the `everyone` row.
   - Open <https://discuss.aerospike.com/g> and choose **New Group**. Name it `release-announcement`. Add the user `release-announcement` as a member. Leave **Owners** empty. An owner is also a member, so that person would be able to create topics in this category and edit the group. Admins can manage the group without an owner. Save the group.
   - Open <https://discuss.aerospike.com/c/announcements/releases-server-client/152>, choose the wrench, then **Security**.
   - Choose **Add a group**, select `release-announcement`, and check **See**, **Reply**, and **Create**. Save the category.
   - A moderator grant is the shorter alternative when `staff` or `moderators` already has **Create** on that tab. On the bot's admin page, choose **Grant moderation…**, then **Forever**. It takes effect immediately and lets the bot moderate the whole forum, so the group above is the smaller permission.
3. If **Bots** is missing, the forum has not picked up that screen yet. Create the account from a private window at <https://discuss.aerospike.com/signup> with username `release-announcement` and an email address you can receive. Then, as admin, open that user and choose **Activate**. After that, create the key at <https://discuss.aerospike.com/admin/api/keys> with user level **Single User**, scope **Granular**, and **topics / write**.
4. In GitHub, on the repository that will run the workflow, open **Settings → Secrets and variables → Actions → New repository secret**. Name it `DISCOURSE_API_KEY` and paste the key. For more than one repository, an organization admin creates an organization secret with that same name and grants it to those repositories. A secret on the `aerospike` org is not visible to a repository in the `citrusleaf` org.
5. On the same page, open **Variables** and set `DISCOURSE_API_USERNAME` to `release-announcement`. The username is not a secret.

Discourse revokes an API key that goes unused for 180 days. A dry run does not count as use.

Do not put the key in a repository file, a workflow log, or chat.

## Where the files go

The reusable workflow lives in this repository. A product repository such as [citrusleaf/aerospike-tools](https://github.com/citrusleaf/aerospike-tools) gets a short caller. That caller does not contain the script or the key.

The tools repository, if it should be able to press the button, gets a short caller. That caller does not contain the script or the key:

```yaml
name: Announce Tools on Discourse

on:
  workflow_dispatch:
    inputs:
      version:
        description: Tools version, for example 14.0.0
        required: true
        type: string
      release-date:
        description: Ship date (YYYY-MM-DD)
        required: true
        type: string
      release-notes-url:
        description: HTTPS release notes URL
        required: true
        type: string
      dry-run:
        description: Print the topic and do not post
        required: false
        type: boolean
        default: true

permissions:
  contents: read

jobs:
  announce:
    uses: aerospike/shared-workflows/.github/workflows/reusable_discourse-release-announce.yaml@<sha>
    with:
      product: tools
      version: ${{ inputs.version }}
      release-date: ${{ inputs.release-date }}
      release-notes-url: ${{ inputs.release-notes-url }}
      dry-run: ${{ inputs.dry-run }}
    secrets: inherit
```

`<sha>` is the shared-workflows commit that contains the reusable workflow. `secrets: inherit` passes `DISCOURSE_API_KEY` from the repository that is running, which would be aerospike-tools. A secret that exists only on shared-workflows is not visible to that run. The secret also has to be granted to aerospike-tools. An organization secret on the `aerospike` org is not automatically available to a repository in the `citrusleaf` org.

GitHub shows Run workflow only to people with write access on the repository that holds this caller. Write access on aerospike-tools is the tools maintainers, not the whole company. For a company-wide button, put this same caller in a private repository and grant that repository the secret.

The caller can run after this workflow is on the default branch. Until then, the preview command above is the dry run.
