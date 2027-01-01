# scripts/nvchecker

Version-drift tracking for the `stuff` overlay via
[nvchecker](https://github.com/lilydjwg/nvchecker), designed to run
from a local cron.

## What it does

A weekly (or however-you-like) cron runs `run.sh`, which queries each
tracked package's supported upstream source (including PyPI, GitHub,
GitLab, Bitbucket, CPAN and hand-defined mappings), diffs against the last
run, and prints a report to stdout. When invoked by cron, non-empty output
is delivered via local mail — so clean runs stay quiet. An entry that returns
no version for two consecutive runs is reported alongside ordinary version
drift so a stale filter does not remain silently invisible.

The same run checks for patches on retained release lines and withdrawn
PyPI releases. These checks use the shipped ebuilds as their baseline.

State lives under `$XDG_STATE_HOME/stuff-nvchecker/` (default
`~/.local/state/stuff-nvchecker/`), outside this repo.

## Requirements

- `dev-util/nvchecker` (installs `nvchecker` and `nvcmp` into `$PATH`)
- Python 3.11 or newer with `packaging`, and `curl` for public release histories
- Portage's Python module for advisory version and mask matching
- A working `cron` delivery (for the notification channel)

## Files

| File | Purpose |
| ---- | ------- |
| `generate.py` | Walks the overlay, emits `nvchecker.toml` by classifying each package's upstream source |
| `nvchecker.toml` | Generated config: one entry per trackable package, skip comments for untrackable ones |
| `run.sh` | Cron-friendly runner: executes `nvchecker`, diffs against last run via `nvcmp`, prints drift |
| `silent_entries.py` | Reports tracked entries missing from two consecutive local-run result sets |
| `release_audit.py` | Checks retained release lines, PyPI withdrawals and exact upstream identities |
| `security_audit.py` | Matches released ebuilds against published OSV and Gentoo advisories |
| `security_backports.json` | Records reviewed fixes and mitigation evidence by package, PV and advisory ID |
| `security_sources.json` | Maps reviewed tagged archives, wheels and repacks to upstream Git commits |
| `tree_baseline.py` | Emits an nvchecker `oldver` baseline from current ebuild PVs, optionally raised to ::gentoo's (`--gentoo DIR`; the CI "what does upstream have that we don't ship?" framing) |
| `nvtemplate_audit.py` | Audits per-package version-template *correctness* — detects templates that have gone stale vs upstream's current scheme (silent omission) |
| `requirements.txt` | Pins the nvchecker version installed by the CI runner |

## Setup

### GitHub token (required — the config has more than 200 GitHub entries)

The GitHub API rate-limits unauthenticated requests to 60/hour per IP,
which is trivially exceeded by this config. Create a personal access
token (public-read scope is enough — a classic PAT with no scopes
works, or a fine-grained token with no extra permissions) and put it
in `~/.config/nvchecker/keyfile.toml`:

```toml
[keys]
github = "ghp_..."
```

`run.sh` looks for that file automatically and passes it via
`nvchecker -k` when present. Without it, most GitHub entries will
fail with "rate limited" after the first ~60 requests and the tool
is effectively useless for GitHub tracking.

### First run

```sh
./scripts/nvchecker/run.sh
```

The first run fetches current upstream versions for every tracked
package and exits after printing `baseline established`. No drift is
reported because there's nothing to diff against yet.

### Cron

Add an entry. Weekly is fine:

```cron
0 6 * * 0 /path/to/stuff/scripts/nvchecker/run.sh
```

For maintainer-only checks that should not enter the committed configuration,
set `STUFF_NVCHECKER_LOCAL_TOML` to another TOML file. `run.sh` appends that
file to its generated run configuration; CI deliberately leaves the variable
unset. This is useful for branch-tip or snapshot channels such as pf-kernel
and per-module Qt5 patch-collection watches.

## Regenerating the config

After adding, dropping, or retargeting packages in the overlay,
regenerate the tracker config:

```sh
./scripts/nvchecker/generate.py
```

The generator classifies each package's newest ebuild by source type, then
applies its package/repository-specific mappings for monorepos, unusual tag
schemes and deliberately pinned consumers:

- `inherit pypi`, or a `files.pythonhosted.org`, `pypi.io` or `pypi.org`
  SRC_URI → PyPI entry
- `github.com/.../archive/` in SRC_URI, `EGIT_REPO_URI` pointing at
  GitHub, or a plain GitHub `HOMEPAGE` → GitHub entry
  (`use_max_tag = true`, which works for both Release-curated repos
  and plain-tagged ones)
- `bitbucket.org/<owner>/<repo>` → Bitbucket entry
- `gitlab.*/<owner>/<repo>`, or a GitLab-style `/-/archive/` URL on any
  host → GitLab entry (with `host = "<instance>"` set for self-hosted
  installs such as gitlab.freedesktop.org, gitlab.gnome.org and
  gitlab.kde.org)
- `inherit perl-module` → CPAN entry (distribution name = `${PN}`)
- `sourceforge.net/project/<slug>/` or `downloads.sourceforge.net/<slug>/`
  → skip comment unless a project-specific watch exists. HTTraQt and
  SOFA Statistics track source tarballs in their RSS feeds. IFEFFIT's
  packaged Ubuntu archive is newer than the SourceForge listing. Its
  letter suffixes use the `portage` sort key included in nvchecker 2.22.
- PySide and Qt Data Visualization track final Qt 6 source releases and
  tags. Check matching Qt base and declarative packages before upgrading.
  QScintilla tracks the publisher's source archive. Fossil tracks release
  tags independently of the version running its website.
- Live-only (`-9999`) ebuilds → skip comment; no release number to track
- Python-2-pinned packages (ebuild name ends `-python2` or inherits
  a `*_py2` eclass) → skip comment; upstream has moved past py2
- `inherit qt5-build` → skip comment; these are fixed KDE Qt5 patch-collection
  snapshots whose branch-tip movement is monitored through the optional local
  config, not ordinary release-version drift
- Anything else → skip comment of the form `custom upstream at <host>;
  hand-add an nvchecker regex/htmlparser entry if tracking is wanted`,
  where `<host>` is the HOMEPAGE domain (falling back to SRC_URI)

Hand-edits to `nvchecker.toml` are overwritten on the next
`generate.py` run. To pin a non-obvious upstream, add the detection
rule to `generate.py` so the classification survives regeneration.

## Maintenance patches and withdrawn releases

A single upstream maximum can hide a patch. For example, an overlay carrying
both 0.12.10 and 1.0.1 needs to see 0.12.12 if another package still requires
`<0.13`. Both the weekly workflow and `run.sh` run this additional check.
To check a few packages directly, without changing cron state, run

```sh
python3 scripts/nvchecker/release_audit.py \
    --gentoo "$(portageq get_repo_path / gentoo)" \
    --only dev-python/caio,dev-python/curated-tokenizers,dev-python/av \
    --details --json /tmp/stuff-releases.json
```

Omit `--only` for the whole generated config. The script uses public HTTPS
feeds without a keyfile. `--jobs` limits concurrent requests (default 6).
The local runner uses `portageq` when available. Set
`STUFF_NVCHECKER_GENTOO` to select another Gentoo checkout.

The short report has four independent sections.

- **Withdrawn PyPI releases** checks every shipped revision against the
  project release list, including versions older than the newest patch.
  A release qualifies when all its published files are yanked. The arrow
  gives the newest available stable version on that line, which may
  already be packaged. Check the linked reason and any local fixes.
- **Maintenance updates** compares the highest shipped version per
  `X.Y` with stable releases on that line. Gentoo can cover a patch only
  on the same line. A newer line in Gentoo cannot hide the update.
  Both runners pass `--newver` to avoid repeating an ordinary upstream
  update already covered by nvchecker.
- **AMD binary releases and installer revisions** covers each retained
  `dev-util/therock-bin` line. The primary GitHub watch follows new
  `therock-X.Y` tags. The companion reads the [AMD installer
  directories](https://repo.radeon.com/rocm/installer/rocm-runfile-installer/)
  and [stable SDK tarballs](https://stable.repo.amd.com/rocm/core/tarball/).
  It compares actual filenames with the package Manifest. A new
  `X.Y.Z` is a patch candidate. A higher `-N` for the same installer
  version calls for checking `MY_BUILD` and a possible revision bump.
  Review missing files and incomplete GPU family coverage before
  updating. The listing check does not download the binaries or detect
  changes to the bytes of a file under the same name.
- **Release history fetch failures** lists lookups that need a retry.
  One unavailable source does not discard other results.

Older lines with a consumer that excludes the newest shipped line get
the newest patch within the consumer's bounds. A pin that prevents
replacement puts the result under `pinned`. Other older lines default to
`rollback`. Use `--details` to see these and gaps in coverage. These are
review hints. The scanner reads literal numeric dependency atoms and
`${PV}` from ebuild text. It cannot resolve arbitrary shell variables,
USE conditions, disjunctions or runtime requirements. Check consumers
before replacing a version. No ebuilds are modified.

The detailed report also checks the highest shipped minor on each older
major branch. For example, shipping 3.7.2 and 5.0.1 can produce both a
3.7.3 patch result and a separate 3.8.0 review hint. The hint respects
the same upstream filters, withdrawal checks and consumer bounds. It
does not change the short report or replace a patch result.

The audit supports PyPI project histories, public GitHub, GitLab and Gitea
tags, GitHub published releases for release-only entries, and configured
regex feeds. Gwyddion and OOMMF use upstream archives. Portconf 1.x
has a separate upstream. ROCm 7.2, XRT 2.21, latex2pydata 0.4 and HDF
4.2 also check the historical tag formats used in the tree. The ROCm
source filters accept both `therock-X.Y` and `therock-X.Y.Z`, adding
the trailing zero only when upstream omits it.

GitHub release pagination stops after finding the retained line heads,
exhausting the feed or reaching 30 pages. Hitting the limit reports a
failed lookup. Patch comparisons cover two to four numeric components
and post-releases. Only PyPI-source entries get yank checks.

A `verified` row records exact identity only. For dates, integers,
letter suffixes and previews, the audit checks the transformed upstream
name. For CPAN it compares the literal `DIST_VERSION` or expanded
`${PV}` to authorized stable MetaCPAN releases including BackPAN.
Incomplete histories, including results over 500 hits, fail explicitly.
For the five repositories in `snapshot_history.py`, it checks a full
GitHub commit ID from the source URL. This does not verify the archive
digest or establish that a version is newest. nvchecker still tracks
new releases independently. Missing identities appear as `unverified`
and unsupported feeds or formats as `unsupported`. The two ebuild
readers use the tree-sitter dependencies in `requirements.txt` and
never evaluate ebuild code.

The JSON inventory records the package, status, current version, target
and supporting detail. It includes `current`, `gentoo` and `latest` rows
alongside the categories above. Local runs save it as `releases.json`
beside `old_ver.json` and print only new or changed alerts, including on
the first run. CI publishes the inventory and the short report with the
usual drift artifact. Outstanding alerts keep the rolling issue open.

## Security advisories

Run the check independently from the repository root with

```sh
python3 scripts/nvchecker/security_audit.py \
    --gentoo "$(portageq get_repo_path / gentoo)" \
    --json /tmp/stuff-advisories.json --fail-on-unmasked
```

The read-only advisory job runs on relevant pull requests and pushes to
`master`, including edits to `profiles/package.mask`, as well as weekly
and manual runs. It checks all released ebuilds so a mask change alone
can expose an advisory. A failed feed, invalid pin or unmitigated
unmasked match fails the job. Download `advisories.json` from the
`security-advisories` artifact to inspect the full result. Only weekly
and manual runs use the GitHub token to check upstream backport changes.
The local `run.sh` stores
`advisories.json` in the state directory and prints unresolved matches
on each run until addressed. A feed failure there exits nonzero but
still rotates the version baselines. Without a Gentoo checkout only
OSV runs.

The checker reads ebuild names and metadata without executing recipes.
It checks released versions, including rollback versions, against
[Gentoo GLSAs](https://security.gentoo.org/glsa/) by package name and
Gentoo version range. Check the indicated architectures, slot and local
patches before acting. An unresolved slot can trigger a review.

For [OSV](https://google.github.io/osv.dev/post-v1-querybatch/), the checker
sends public PyPI names and upstream versions without Gentoo revisions,
plus full Git commit IDs from supported public archive URLs and git-r3
pins, and source identities from `security_sources.json`. Release watches
are independent. The security checker uses
explicit nvchecker PyPI mappings, reviewed aliases such as PyTorch to
`torch`, and matching PyPI project homepages.

`outside_pypi` lists unmapped releases. `git_sources` maps each queried
commit to the ebuilds referencing it. These include optional dependencies
and test inputs. `git_gaps` lists unresolved commit variables and dated
snapshots without a recognized pin. Static parsing can miss dynamic
shell expressions. An empty OSV response can mean a commit is unindexed.
Live ebuilds, other bundled dependencies and withdrawn releases still
require separate review.

The subset in `texlive_collection_gaps` lists aggregate TeX Live snapshots
without a single Git identity. These remain in `git_gaps`. To determine
component coverage, open the same run's `overlay-regressions` artifact.
Check `texlive-summary.json` for current inventory, successful queries,
snapshot drift and unresolved findings. Match the full package version
including its Gentoo revision to the `cpv` column in
`texlive-collections.tsv`. An absent row, deferred snapshot or stale
report gives no coverage for the new release. Prioritize unlinked scripts
and libraries in `texlive-executables.tsv`. A mapped file only identifies
the specific component. See the [TeX Live checks](../qa/README.md) for
local verification and replay.

For archives without literal pins, verify the distfile against its Manifest
first. Record the package and PV without the Gentoo revision in
`security_sources.json`. Include the DIST filename, size, BLAKE2B and
SHA512. Establish the component commits from the archive's Git PAX comment,
signed build provenance, upstream release manifest or a byte comparison
with the upstream source tree. A matching subtree alone cannot establish
a unique historical checkout.

For a package in the source registry, add each new released PV with its
reviewed input. Every retained revision must select the recorded source
through `SRC_URI`. An unused entry in the shared Manifest is insufficient.
Keep records through revision bumps and remove them with the last revision
of that PV. Changes to comments and post-install messages need no re-pin.

The report lists malformed, duplicate, unmatched and stale records in
`pin_errors`. These make the scanner return 2 even under `--quiet`.
The checker still queries valid recorded commits. Findings for keys
without a matching ebuild appear under `orphan_findings`, separate from
the active releases. A mismatched source cannot receive mitigation
credit. A clean OSV response cannot clear a pin error.

For Git matches, `git_fixes` lists explicit fix commits when OSV names one
repository. A last-affected revision alone does not establish a fix. Verify
the applicable branch and patch before recording a backport.

Use the [security policy](../../SECURITY.md) for triage. Check each
advisory's scope, aliases, architecture, build options and fixed branch.
A release and its bundled components can have separate rows for the same
advisory. Resolve them independently. A fix to one does not automatically
protect another.

Record each reviewed correction in `security_backports.json`. Include the
package, advisory IDs, Manifest evidence for each PV and the source commit
for Git matches. Record the patch filename and SHA256 of its bytes under
`files/`. The checker follows unconditional patch applications using the
[patch replay helpers](../qa/patches.py). A reference in a comment or a
conditional branch cannot establish that the fix runs. A custom
`src_prepare` must invoke a recognized preparation hook or apply the
patch directly. The checker accepts implicit preparation for the
default phase, cmake and unmodified distutils-r1. For a disabled
component, record the exact unconditional CMake switch. Changing a fix or
losing it in any revision reopens review. Masked, patched and disabled
rows stay visible.

### Monitoring backports

Run the read-only monitor from the overlay root. Local tokenless checks
are supported. CI provides `GITHUB_TOKEN` for GitHub API requests.

```sh
python3 scripts/nvchecker/backport_watch.py --json /tmp/backports.json
```

The weekly and manual advisory job compares upstream evidence with
`backport_watch.json`. Registered advisory IDs and GitHub pull request links
in the registered patches determine coverage. The monitor also follows
llama.cpp PR 34105 while the alternative RPC fix from PR 35110 is in use.
Each ID tracks explicit OSV fixed events or withdrawal. An empty list
means no published fixed event. Pull request merges track the merge
commit. Head movement alone on an unmerged proposal and changes to the
live plugin's decoder submodule are informational. A change of pull
request state, merge commit or OSV evidence needs review. Missing or
obsolete watches and failed lookups also fail the job.

The summary identifies the affected packages. Download `backports.json`
from the security-advisories artifact to compare expected and current values.
Review the patch against the actual upstream change and rerun the affected
package tests. Update only reviewed entries in `backport_watch.json` using
the corresponding `current` arrays. Remove obsolete entries when retiring
their registry records. The monitor never edits ebuilds or grants advisory
exceptions.

## Auditing template staleness

The drift report tells you when upstream *moves*. It cannot tell you when a
package's **version template silently stops matching** — if upstream changes its
tag scheme (a new major, a tag-prefix rename, a build-counter reset, an
even/odd-minor convention drop), a `github` entry's `include_regex` /
`from_pattern` can quietly match nothing or latch onto a stale tag, and the
package then reads "up to date" forever while its releases go untracked. That is
a silent, permanent omission a normal drift run cannot surface.

`nvtemplate_audit.py` catches it. For every tracked package it compares three
things — our newest ebuild PV, what the rendered template in `nvchecker.toml`
currently resolves, and upstream's true newest release — and buckets each entry:

```sh
python3 scripts/nvchecker/nvtemplate_audit.py            # all entries
python3 scripts/nvchecker/nvtemplate_audit.py --only cat/pkg,cat/pkg2
python3 scripts/nvchecker/nvtemplate_audit.py --source github
```

It reads the **rendered** filter straight from `nvchecker.toml` (so it audits
exactly what nvchecker uses) and reaches GitHub via `git ls-remote --tags` — the
git protocol, *not* the REST API — so it needs **no token** and is not subject to
the 60 req/hr limit. Needs network → run with the sandbox disabled.

Verdicts, most-actionable first:

| Verdict | Meaning |
| ------- | ------- |
| `UNRESOLVED` | the template matches **nothing** — almost certainly broken; fix now |
| `OMISSION-SUSPECT` | a version-like upstream tag newer than our matched latest is **excluded** by the filter — either a scheme change (fix) or an intended exclusion (a monorepo sibling family, a prerelease, an odd-minor dev release); needs human eyes |
| `SHAPE-DRIFT` | the resolved value's form differs from our PV's form (part count / prefix) — the mapping may have drifted |
| `WE-SHIP-NEWER` | our PV > upstream latest (usually benign: errata suffix, snapshot) |
| `SKIP` | source type not covered by this pass (cpan / gitlab / bitbucket / regex) — hand-check |

`OMISSION-SUSPECT` has a known intended-exclusion tail (deliberate one-repo-two-
package splits like `dev-ml/ocamlfuse` vs `dev-ml/fuse3`, monorepo sub-package or
sibling-artifact tag families, and the `media-gfx/darktable` even-minor policy).
The detector flags them for a glance; it never auto-edits. Nightly / build /
foreign-project tag channels (ROCm `therock-*`/`llvmorg-*`, calver `…a` alphas,
`YYYYMMDD` dates) are suppressed so they don't recur as noise.

When a fix *is* needed, correct the template in `generate.py` (the
`GITHUB_TAG_FILTERS_BY_PKG` / `GITHUB_TAG_FILTERS` / `SPECIAL_SOURCES` dict), and
if the scheme change also touched packaging, keep the ebuild PV / SRC_URI in step
so `upstream tag → nvchecker value → PV` line up. Then regenerate and re-audit the
one entry. The report is a point-in-time worklist (default `/tmp`), not committed.

## Output shape

Clean runs with no changes or new alerts stay silent.

Drift run: stdout looks roughly like

```
stuff overlay — nvchecker report
run: 2026-05-01T06:00:00+02:00

== version drift ==
dev-python/hyperspy 2.3.0 -> 2.4.0
dev-python/bokeh 3.4.1 -> 3.5.0
sci-physics/mantid 6.15.0.3 -> 6.16.0
```

Each line is `<category/pkg> <old> -> <new>`. Use it as a worklist
for the next round of bumps; run `emerge --ask =<atom>` locally to
test before committing. If the report also contains a
`no version for 2+ consecutive runs` section, audit those entries' source and
filter rules before treating the remaining list as complete.

## CI runner

The same `nvchecker.toml` is consumed by `.github/workflows/nvchecker.yml`.
Alongside the advisory check, pull requests and relevant pushes run
the offline tests and regenerate `nvchecker.toml`. A stale file fails CI. A
weekly upstream scan runs on Mondays at 06:00 UTC. It builds its baseline from
current ebuild PVs (via `tree_baseline.py`) rather than persisting last week's
upstream snapshot, so it answers a different question. It also passes a sparse
::gentoo checkout (`--gentoo`), so a package counts as current when ::gentoo
already ships the upstream version, as with the ROCm 10.1 stack the overlay
follows from it:

| Runner | Baseline | Question answered |
| ------ | -------- | ----------------- |
| local cron (`run.sh`) | last run's upstream snapshot | "what changed upstream since last week?" |
| CI (`nvchecker.yml`) | newest of current ebuild PVs and ::gentoo's (`tree_baseline.py --gentoo`) | "what does upstream have that neither we nor ::gentoo ship?" |

The two can coexist — the local runner's state lives in
`$XDG_STATE_HOME` outside the repo and doesn't touch CI in any way.
CI uploads drift data, missing versions and the release audit as a 30-day
workflow artifact. Any drift, missing entry or release alert opens or updates
the rolling GitHub issue. A clean run closes it.
Because CI is stateless, an entry missing from one weekly result is only a
warning there; the local runner requires the miss to persist across two runs.

## Design notes

- **No state in the repo**: `old_ver.json` / `new_ver.json` for the
  local runner live in `$XDG_STATE_HOME`; CI runs are entirely
  stateless against the worktree. The only thing version-controlled
  is the generated config and the scripts.
- **Silent on success (local)**: cron mails on non-empty stdout, so a
  clean week doesn't fill your inbox.
- **Network failures do not fail the run**: `run.sh` does not pass
  `--failures` to `nvchecker`, so a failed fetch does not make the whole run
  exit nonzero. Errors are still logged at the configured `error` level and
  may therefore produce cron mail; two-run persistence is required before a
  missing entry is added to the structured report. CI uses the same nonfatal
  convention and surfaces a one-run missing entry as a warning.
