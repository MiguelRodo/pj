# Launch an agent with pj

Run `pj` to start your chosen agent in `~/planning` or the directory set by
`PJ_WORKSPACE`. Use it when you want to work across managed repositories.
You can also open a single checkout in your usual agent without installing pj.

| What you want | What to use |
| --- | --- |
| Check a standalone update after confirming support in `pj --help` | `pj self-update --check` |
| Check the selected agent without launching it | `pj --show-default` |
| Start Codex, Copilot or Antigravity for one session | `pjcd`, `pjcp` or `pja` |
| Add the [github-projects skill](https://github.com/MiguelRodo/github-projects-skill) to the current repository | `pj --add-skill` |
| Connect the current repository to a GitHub Project | `pj --init` |
| Check an existing repository’s Project configuration | `projects contract validate --root .` with the optional [projects CLI](https://github.com/MiguelRodo/github-projects-skill/blob/main/docs/cli.md) |

The skill tells the agent how to handle issues and Project fields. The
`projects` command can perform common operations directly. The similarly
named [project-bootstrap skill](https://miguelrodo.github.io/projects/) is for
setting up a wider project across Drive, GitHub and ChatGPT.

## Install

On Debian or Ubuntu, after configuring the
[`apt-miguelrodo`](https://github.com/MiguelRodo/apt-miguelrodo) repository,
install or upgrade the released package with:

```bash
sudo apt-get update
sudo apt-get install -y pj
```

The APT package is imported from a versioned GitHub Release of `pj`; it does not
track unreleased commits on `main`.

Alternatively, with `setupmjr` installed:

```bash
setupmjr install --pj
pj --show-default
```

`setupmjr` follows the floating `v0` release tag. For a direct checkout of that
same release line:

```bash
git clone --depth 1 --branch v0 --single-branch https://github.com/MiguelRodo/pj.git
cd pj
bash install.sh
```

The user installer creates the planning workspace and adds managed sections
to your home and workspace `AGENTS.md` files. It does not sign you in to an agent.
Check `pj --help` and `pj --show-default` before starting a session.

The installer chooses a user bin directory and records it so later installs can
migrate installer-owned launchers safely. Set `PJ_BIN_DIR` when you want a
specific absolute or home-relative location:

```bash
PJ_BIN_DIR='~/tools/bin' bash install.sh
```

The installer refuses unrelated commands at `pj`, `pja`, `pjcp`, `pjcd` and
`pj-update-skills`. Reinstalling preserves saved backend/model choices and user-owned guidance. The
detailed installation and migration guarantees live in `AGENTS.md` and the
regression suite rather than being duplicated here.

## Publishing a release

Run [Go Version and Release](.github/workflows/go-version-release.yml) on
tested `main` with an exact `version` or a `bump_type`. A full `vX.Y.Z` tag push
also triggers publication. Check the immutable release archive, checksums
and architecture-independent Debian package. The
[APT importer](https://github.com/MiguelRodo/apt-miguelrodo/actions/workflows/import-pj-release.yml)
runs hourly or on demand. Retry a failed import with that version and verify
the signed index instead of rebuilding the package.

## Standalone releases and updates

Use Bash and Python 3.8+ on Linux, including HPC and WSL, or macOS.
The release archive works on amd64 and arm64. Start by checking
`type -a pj` and `pj --help` if pj is installed. Release v0.1.6 predates
this feature and can interpret `self-update` as a prompt. Standalone installation
and self-update are available from [v0.2.0](https://github.com/MiguelRodo/pj/releases/tag/v0.2.0).

### First installation

Download and review the bootstrap script in an empty directory. It selects
GitHub’s latest stable release. To select a particular release, append
`--version X.Y.Z` with the three version numbers.

```bash
curl -fsSL https://raw.githubusercontent.com/MiguelRodo/pj/v0.2.0/self-update.py -o self-update.py
python3 -I -B self-update.py --install
```

The bootstrap defaults to `~/.local/bin`. Set `PJ_BIN_DIR` to choose another
physical directory below your home directory. The installer creates private
directories. Existing bin and data directories, including `~/.local` for the default layout, must belong to you and allow
only you to write. The bootstrap refuses an existing launcher on
PATH or a recorded installation. It runs the release’s installer for initial
workspace, alias and guidance setup. If setup fails, correct the reported
path or permissions and rerun the same command. Changing the bin directory
keeps the previous launcher until the new launcher and aliases are in place.

### Existing installations

For an older user-local installation, rerun the original installer from a
compatible release in the same location. Confirm `pj --help` lists
`self-update`. Untagged checkouts require an explicit version for the
first update. Offline rollback also works after restoring an unversioned
installation. Keep the existing installer for recovery.

| Goal | Command |
| --- | --- |
| Read release metadata without changing files | `pj self-update --check` |
| Upgrade only when a newer stable release exists | `pj self-update` |
| Select a specific stable release, including a downgrade | `pj self-update --version X.Y.Z` |
| Restore the previous scripts offline | `pj self-update --rollback` |

Only the exact leading command in `pj` selects maintenance. Use
`pj -- self-update` to send those words to your agent. `pj --update-skill`
continues to update the managed GitHub Projects skill separately.
A compatible [setupmjr](https://miguelrodo.github.io/setupmjr/install.html#updating-installed-tools)
can run `setupmjr update --all` to update pj alongside other installed tools.

### Verification and recovery

The bootstrap script and updater trust GitHub over HTTPS. They require a
single uploaded archive for the tag and verify its GitHub SHA-256 before
reading the expected regular files. Older releases are mutable and v0.1.6
has no independent signature asset. For immutable releases, the updater also
runs [gh release verify-asset](https://cli.github.com/manual/gh_release_verify-asset)
when GitHub CLI is installed. A failed verification aborts the operation.
If `gh` is absent, it warns that only the API digest was checked.
The updater stages the launcher, skill
updater and release helper beside their targets. It preserves aliases,
preferences and guidance, and stores the previous scripts and hashes in
`${XDG_DATA_HOME:-$HOME/.local/share}/pj/previous-release.json` for offline
rollback. Keep that directory private. Each replacement is atomic, though
a power loss can interrupt the sequence. Run the original installer again
if the launcher cannot start.

For an APT installation, refresh the package indexes and run
`sudo apt-get install --only-upgrade pj`. Resolve duplicate copies on PATH first.
Rebuild a root-owned container from reviewed pins instead of running as root.

## Configure the backend and model

Inspect or change the saved default backend:

```bash
pj --show-default
pj --set-default codex
pj --set-default copilot
pj --set-default antigravity
```

Inspect or change per-backend model choices:

```bash
pj --show-models
pj --show-model codex
pj --set-model codex MODEL
pj --reset-model codex
```

`PJ_DEFAULT_BACKEND` overrides the saved default for the current environment;
`PJ_BACKEND` is a one-run generic launcher override. `PJ_CODEX_MODEL`,
`PJ_COPILOT_MODEL` and `PJ_ANTIGRAVITY_MODEL` similarly override model selection
for one invocation.

## Run

Prompt-launched terminal sessions stay conversational by default. Use `-o` or
`--oneshot` in the leading `pj` option prefix for a single-turn run:

```bash
pj "Review this repository"
pj -o "Review this repository once"
pjcp -o -- "Treat -this-fragment as prompt text"
```

`pj` consumes only the contiguous leading prefix of recognised launcher options.
The first ordinary token starts prompt text, so later dash-prefixed fragments are
not re-parsed as `pj` flags. A leading `--` forces the remainder to prompt text;
a later `--` can separate agent-specific options from the prompt.

## Administration queue

These compatibility forms select the same administrative queue:

```bash
pj -i
pj --implement-issues
pj --implement-chat
```

Queue mode is administrative-only by effect. It may administer GitHub issues and
Projects, but it does not perform or delegate the substantive task represented by
an issue. The canonical `github-projects` skill and each repository's resolved
`.projects` contract own routing, authority, mutation and readback semantics;
`pj` only orchestrates them.

Choose a managed Project and, optionally, a sub-project. The checked contracts
resolve where its issues live; you do not need to supply the issue repository.
A repository selector is an optional diagnostic restriction. Selectors combine
by intersection:

```bash
pj -i --project work
pj -i --project work --subproject tools
pj -i --repo example/issues --project work --subproject tools
```

The default agent policy is deterministic-first `auto`:

```bash
pj -i --agent=auto
pj -i --agent=before
pj -i --agent=after
```

`auto` runs the canonical deterministic path first and starts a model only when
canonical fallback or review is required. `before` deliberately gives the
preflight-bounded work to an agent before deterministic execution. `after` runs
deterministic processing first and then starts an agent with the resulting
receipts. Hard-stop receipts are not retry authority.

Under `auto`, `before` and `after`, if the canonical tooling is unavailable, `pj` keeps processing
bounded and tells the operator to refresh the shared skill rather than inventing
GitHub Project semantics locally.

## Initialise a repository

From inside the implementation repository, express the managed Project and
optional sub-project. For a new Project, use its owner and number from the web
address (the number is prompted when omitted):

```bash
# Issues live in this repository.
pj --init --project work --project-owner example --project-number 40

# Issues live in a central store checked out in PJ_WORKSPACE.
pj --init --project work --issue-store example/issues --project-owner example --project-number 40

# This repository implements a sub-project within that managed Project.
pj --init --project work --issue-store example/issues --subproject tools --project-owner example --project-number 40
```

Onboarding derives the required labels and reconciles both the central store's
configuration and this repository's configuration. It previews changes across
checkouts and asks for confirmation; add `--yes` to confirm that preview in a
script. Existing matching configuration is preserved, repeated setup is a
no-op, and conflicting topology stops before writing. An existing Project's
identity and issue store are reused, so later runs can omit those details.

The central store must already have exactly one local checkout under
`${PJ_WORKSPACE:-~/planning}`, identified by its checked contract or exact
GitHub origin. New configuration is prepared on local onboarding branches
when a checkout is on its default branch. Review, commit and open a PR through
each affected repository's normal workflow; onboarding does not publish these
changes. Existing issues and their Project membership are not migrated.

`pj --init` without options still offers guided setup, including existing
repository-backed single and multiple Projects. Choosing a separate issue
store enters the same semantic reconciliation flow. The canonical skill owns
all contract and routing logic; `pj` installs it when needed and forwards setup
arguments to its `init-project.sh`. Python 3 is required for semantic setup.
With the optional `projects` CLI installed, guided setup can apply standard
fields and the Backlog view to the live Project. Organisation-wide schema
changes require separate approval. To install just the skill, stop after
`pj --add-skill`. Check that `gh skill install --help` works first.

For the lower-level operation that only adds the shared skill, use:

```bash
pj --add-skill
```

This installs the skill pinned to `main` at project scope but deliberately leaves
`.projects` setup to the skill initializer. If the skill is already present,
`--add-skill` is a no-op and points to `pj --update-skill`; `--init` continues into
the existing initializer. A legacy `github-project-admin` install is left to the
updater rather than creating two competing skill copies.

## Update the shared Project skill

Use the maintained updater entry point:

```bash
pj --update-skill
```

It refreshes `github-projects` across repositories that already carry the current
or legacy skill while preserving the operator's checked-out work and respecting
protected branches. It does not add the skill to a new repository. The legacy
`pj-update-skills` command remains only as a compatibility shim. Detailed updater
safety and branch-handling contracts live in `AGENTS.md` and the updater tests.

## Managed agent guidance

The installer maintains bounded blocks in `~/AGENTS.md` and
`${PJ_WORKSPACE:-~/planning}/AGENTS.md`, preserving unrelated user content and
handling backend instruction entry points conservatively. The home block carries
user-level operator rules. The workspace block is only a dispatcher into the
target repository's `AGENTS.md`, resolved `.projects` contract and installed
`github-projects` skill.

The home guidance also contains the opt-in `agy` delegation policy. Treat that
installed guidance as authoritative rather than copying its safety and permission
rules into this README.

## Testing

Run the complete offline suite:

```bash
for f in tests/*.sh; do bash "$f"; done
```

## Scheduled deterministic administration

For an unattended scheduler, use `PJ_WORKSPACE=/absolute/workspace pj -i --agent never`
(optionally add exact `--repo OWNER/REPO --project KEY --subproject KEY` selectors).
No schedule is installed by pj. Set PATH explicitly in your scheduler.
Install Bash, Python 3, authenticated `gh` with repository and Project access,
and the optional `projects` CLI for deterministic writes. Refresh the canonical
managed helper with `pj --update-skill`; it must advertise
`github-projects/queue-unattended/v1`. Upgrade pj first, then refresh the skill
before enabling this invocation. No matching CLI/helper package version is required.
Preflight must also advertise `github-projects/queue-unattended-discovery/v1`.
Prose with zero or multiple relevant managed memberships stays queued without
inferring a Project; discovery reports a bounded aggregate skip count and
continues with independently resolved candidates. Interactive preflight still
requires explicit resolution. Malformed or edited structured authority remains
a failure.

`never` does not select a backend or start/prompt an agent. Prose, unsupported
requests and mandatory reviews of either timing stay queued without writes.
Each skipped candidate is reported, followed by success/skipped/blocked counts.
An empty queue exits quietly with 0; skips also exit 0. Missing/incompatible
helpers or tools, preflight/access failures, blocked receipts, partial writes
and failed readback exit nonzero. Ordinary `auto`, `before` and `after` policies
retain their existing fallback and review behaviour.
