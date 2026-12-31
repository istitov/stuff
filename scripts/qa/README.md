# Overlay audits

Run these commands from the root of a trusted checkout. Use Python 3.11 or
later with the [Python dependencies](../nvchecker/requirements.txt),
pkgcore, pkgcheck, GNU patch, Git and curl. Run the offline tests with
`python3 -m unittest discover -s scripts/qa`.

## Prepare metadata

```sh
pmaint regen "$PWD"
```

Regenerate after editing ebuilds, changing eclasses or syncing the Gentoo
master. The scripts read expanded metadata from the ignored
`metadata/md5-cache/` directory and compare each ebuild digest. Changes
in inherited eclasses alone do not change that digest. The scripts accept
`--root DIR` for a prepared checkout. Store reports outside the repository.

## Dependencies skipped by pkgcheck

The **portage-plans** job in Package checks runs only on scheduled and manual
runs of trusted `master`. A PR runs offline regression tests. The resolver can
source ebuilds, so do not run it on unreviewed code.

Use a GNU/Linux amd64 machine, a trusted Gentoo master matching pkgcheck's
configuration, Python with venv and pip, GNU tar, xz, curl, GnuPG and gpgv.
From the overlay root, as a regular user, run

```bash
set -euo pipefail
scratch=$(mktemp -d)
pmaint regen "$PWD"
pkgcheck scan --keywords UncheckableDep --reporter JsonStream > "$scratch/notices.jsonl"
bash scripts/qa/ci-portage.sh "$scratch/solver"
"$scratch/solver/venv/bin/python" scripts/qa/portage_plans.py \
    --gentoo /var/db/repos/gentoo --notices "$scratch/notices.jsonl" \
    --output "$scratch/plans" --jobs 2
```

Setup downloads the current signed amd64 OpenRC stage (about 270 MiB),
verifies its signed index and archive with pinned Gentoo release keys and
extracts only its installed package database into a fresh Portage venv.
Both signatures must match the weekly release key and signing subkey pinned
in `stage_signatures.py`. Review those fingerprints alongside the key bundle
in `ci-portage.sh` during key rotation. Allow three days for the index and
14 days for the weekly stage, including the corresponding signature dates.
The checks allow five minutes of clock skew into the future.

The wheel has a pinned SHA-256. Refresh the wheel pin alongside the Portage
requirement in `scripts/nvchecker/requirements.txt`. Reuse the solver directory
for offline reruns with fresh output paths. Record the stage hash and Gentoo
tree revision when comparing runs.

The checker compares the full scan with expanded dependency fields containing
atoms with more than 16 conditional USE dependencies. A new affected version
gets plans automatically. Missing, duplicate, unsupported or empty results need
review. Each affected llama.cpp, Stable Diffusion and vLLM recipe gets default
and CUDA plans plus ROCm with both default targets and `gfx1100` alone. vLLM
also gets a CPU plan. The solver uses the base amd64 23.0 profile, testing
keywords, profile Python defaults and a private configuration per plan.
It accepts licenses only for simulation. Unkeyworded live and patch snapshots
get an exact target-only keyword entry. No package masks are bypassed.

Read `results.tsv` and individual logs in the output directory or the
`portage-plans` workflow artifact. A failed or timed-out solve, missing target,
inactive dependency or mismatched GPU provider fails the job. A successful
plan checks dependency resolution with build dependencies. It cannot verify
a build, a GPU or a user's upgrade path.

The read-only solver and full package scan share the existing
`pkgcheck-failure` issue on master. A separate reporting job updates
it when either check fails and closes it only when both checks pass.

## EAPI 9 migration

```sh
python3 scripts/qa/eapi.py --gentoo /var/db/repos/gentoo
```

For each ebuild, the TSV shows inherited eclasses whose declared EAPIs
exclude 9 and those without a declaration. The script checks cached
eclass digests against the checkout and its Gentoo master. Start with
EAPI 8 rows where both lists are empty. Inheritance can change with
the EAPI, so inspect conditional inherits, removed helpers and changed
defaults before testing a migration.

## Before publishing a bundle

Compress new extra-stuff bundles with `xz -9e -T1` to keep the stream
single-threaded. Check the block count with `xz --list`. Preserve existing
tags and use a new suffix when changing a published archive.

```sh
tar -cf - -C payload . | xz -9e -T1 > bundle.tar.xz
xz --list bundle.tar.xz
python3 scripts/qa/distfiles.py --tags --remote bundles sci-misc/llama-swap
```

Omit the package to check every bundle, including URLs inherited through
eclasses. The weekly and manual nvchecker workflow runs that full check.
It compares the referenced tag names to the public extra-stuff repository.
Publish the signed bundle tag first. A local distfile can satisfy a local
build even if all public mirrors fail.

The JSON Lines report gives each URL's final HTTP status or curl error.
At least one URL per checked file must succeed. Inspect the remaining
mirror failures separately. A 2xx response establishes reachability only.
The command does not verify signatures, download complete remote archives
or modify distfiles.

```sh
python3 scripts/qa/distfiles.py --distdir /var/cache/distfiles net-libs/libjuice
python3 scripts/qa/distfiles.py --remote primary --timeout 90 sys-kernel/pf-sources
```

The default local check compares all expanded filenames against the thin
Manifests. With `--distdir`, it checks size and every recorded digest of
each available file. Uncached files are informational. Read errors, digest
mismatches and Manifest inconsistencies fail the run. Scope large checks
to packages when using a shared cache.

Remote modes are opt-in. `primary` stops after the first responding source,
`bundles` checks extra-stuff mirrors, `standard` skips bulk TeX Live and
crates.io URLs, and `all` probes every declared URL. Limit a run with
`--jobs` and package names. Reserve `all` for small selections. The checker
tries a bounded range request for servers that reject HEAD. It translates
CPAN and GNOME mirror aliases. Portage may also find a filename on a Gentoo
mirror even when its declared upstream URL fails.

## During a bump

Run `python3 -m unittest discover -s scripts/qa -p test_ci.py` to check
exact package masks offline. When replacing an ebuild, review whether
the replacement is still affected before changing its mask. Version
ranges may intentionally cover future releases. A repository mask
here only applies to ::stuff. A matching Gentoo revision cannot satisfy it.
The [online advisory check](../nvchecker/README.md#security-advisories)
independently tests the resulting release set.

```sh
pkgcheck scan > ../pkgcheck.txt
python3 scripts/qa/dependencies.py --lint ../pkgcheck.txt > ../dependencies.tsv
python3 scripts/qa/patches.py > ../patches.tsv
python3 scripts/qa/use_matrix.py > ../backends.tsv
python3 scripts/qa/retention.py --gentoo /var/db/repos/gentoo > ../retention.tsv
```

- **Python dependencies** compares the first suitable source archive or wheel
  with expanded dependency declarations and interpreter targets. It reads
  static metadata without running build hooks. Check aliases, conditional
  dependencies, generated metadata and patches before changing a bound.
  The default archive limit is 128 MiB. Adjust with `--max-mib`.
- **Patches** lists per-version references, upstream notes and links found
  in headers, matching file contents, offsets, fuzz and reverse matches.
  The checker replays a single literal `PATCHES=(...)` or `PATCHES+=(...)`
  array in order on temporary copies of bounded regular files from verified
  tarballs, ZIP archives or wheels. A literal subdirectory in
  `S="${WORKDIR}/<source>/<subdir>"` can disambiguate a matching target.
  When multiple cached archives contain the same filenames and the recipe
  leaves `S` at its default, the checker looks for a complete ordered replay
  in one `${P}/` tree. It accepts clean matches and line offsets there if
  other trees only have unrelated or ambiguous paths. A competing successful
  application, reverse match or fuzz keeps the result ambiguous.
  The checker handles simple file additions and prepends in memory.
  Each version starts fresh. If a patch fails or its targets cannot
  be resolved, subsequent patches are checked against pristine sources and
  the detail column records the fallback. Other references, including
  `eapply` calls and dynamic arrays, get independent probes. The script
  does not run shell commands from ebuilds. Check USE guards, generated
  files, line endings and preparation steps before dropping a patch.
  In particular, check the archive column when a generic target such as
  `CMakeLists.txt` appears in multiple inputs. An auxiliary tarball may be
  the only cached source. For a dependent patch, replay the earlier edits
  in recipe order with GNU patch and zero fuzz on a temporary copy.
  Include eclass patchsets (Qt 5), DISTDIR patches (TeX Live), and earlier
  `eapply` calls (xdna-driver). Caffe2 rewrites its compressed patch array
  and edits CMake files before `cmake_src_prepare`. Verify that stack on
  the prepared source even if the independent probes look clean.
  The replay accounts for jxrlib's explicit CRLF conversion before
  applying patches. An unreadable archive produces a diagnostic row and
  the remaining archives are still checked.
  `--fail-on-review` flags unresolved references and suspicious applications.
- Both archive tools accept repeated `--distdir DIR` and optional package
  names. Missing archives, live sources and unsupported formats limit coverage.
- **USE matrix** evaluates the parent REQUIRED_USE and direct amd64 provider
  candidates for vLLM, llama.cpp and stable-diffusion-cpp. The matrix uses
  one supported backend at a time, gfx1100 for ROCm and individual Python
  targets. It omits recursive resolution, user settings, provider REQUIRED_USE,
  blockers, builds and hardware tests. Use `--gentoo DIR` for another master.
- **Retention** tracks the last three releases, earlier major lines,
  package-specific holds and matching consumers. Claude Code follows only
  the latest installer release. The checker considers conditional
  branches together. The Gentoo path supplies CUDA toolkit versions.
  Review runtime pins, external consumers, slots, masks and USE constraints
  before acting. A review row never authorizes a removal.

## Compare QA results

Capture a baseline on a clean tree, then compare after editing. Use the same
pkgcheck version, options and Gentoo snapshot on both sides.

```sh
pkgcheck scan -R JsonStream > ../before.jsonl
python3 scripts/qa/regressions.py ../before.jsonl
```

The second command runs a fresh scan or accepts a second JSON Lines file.
Exit status 1 means new findings. Every version and detail counts, so a new
release can repeat an older warning. The tool reports resolved findings
separately. Replace the baseline only after review. Keep running the normal
[CI gates](../../CONTRIBUTING.md#before-pushing).

## Scheduled regression checks

The weekly and manual nvchecker workflow runs the overlay checks in a
read-only job. The pkgcheck container expands the ebuild metadata and
exports the Gentoo ebuilds, mask file and cache for the Python runner.
The job uploads the TSV reports. Run the same checks from a trusted
checkout with a prepared Gentoo tree.

```sh
pmaint regen "$PWD"
python3 scripts/qa/ci.py --gentoo /var/db/repos/gentoo \
    --distdir /var/cache/distfiles --output ../qa-reports
```

Replace `--distdir /var/cache/distfiles` with `--fetch` to download the
source sample to temporary storage. The sample covers all retained releases
of caio, curated-tokenizers, sse-starlette, blis, confection, cymem,
murmurhash, preshed, spacy, srsly, thinc and weasel. Downloads are limited
to PyPI sources and spaCy's matching numbered release tag on GitHub.
Each archive must match its Manifest. The limits are 16 MiB per archive and
96 MiB across distinct archives. The job checks the aggregate budget
before it downloads the first file.

CI checks the expanded Python dependencies, target conflicts and patch
application, including BLIS's double-transpose fix. For spaCy release
archives, the checker reads the literal project name and version from
`spacy/about.py`, runtime requirements and Python range from `setup.cfg`,
and build requirements from `pyproject.toml`. No source code runs.
Check the notes column for incomplete metadata. In particular, the cymem
and murmurhash archives currently lack explicit runtime requirements.
The bound check detects a missing upper limit, but does not compare its
numeric value. Missing archives, empty reports and patches requiring fuzz
fail the job. The three reviewed build bounds for caio and curated-tokenizers
are scoped to exact versions. Revisit them when requirements change.

The retention report covers the whole overlay. A new review candidate
needs a maintainer decision. The direct dependency matrix checks llama.cpp,
stable-diffusion-cpp and vLLM across declared backends and Python targets.
It does not build the applications or replace a full dependency solver.

The weekly and manual job also runs the ML matrix. Run it independently with

```sh
python3 scripts/qa/ml_stack.py --gentoo /var/db/repos/gentoo > ../ml_stack.tsv
```

Each visible vLLM release is checked alone and with the newest visible
overlay ComfyUI and Unsloth releases, with Studio off. The checker uses
one declared Python target at a time, CPU, CUDA or ROCm with gfx1100,
distributed PyTorch and Caffe2 with Gloo, and the CPU wheel or the source
Triton GPU provider as appropriate. It checks the
PyTorch pin, the TorchAudio Python target and shared dependencies including
Transformers, Tokenizers, Numba, llvmlite and NumPy.

On amd64 the CPU backend requires the CPU-enabled Triton 3.8.0 fork.
Use matching entries in `package.use` for the CPU plans.

```text
dev-python/vllm cpu -cuda -rocm
virtual/triton cpu
```

This selects `dev-python/triton-cpu-bin`, which conflicts with the other
providers of the same Python module. The upstream wheel also contains
NVIDIA tools and requires acceptance of its licenses. On a host with a
visible GPU, run CPU inference with `TRITON_DEFAULT_BACKEND=cpu`. For CUDA
or ROCm, leave `cpu` disabled on both packages and enable the desired GPU
backend on vLLM and its dependencies.

The report lists the newest eligible provider in consumer-first order.
A conflict on that path fails the check even if an older provider would
work. The scope is the named packages in `ml_stack.py`, the first branch
of each any-of group and ebuild defaults with the flags above. Blank
cells mean the selected edges did not request that package. Other
transitive dependencies, profile overrides, blockers and backtracking
require an independent Portage run. Use a clean root to confirm changes.

## TeX Live snapshot provenance

Use a fresh metadata cache and local compressed TeX Live package databases.
Give each database a distinct filename, for example
`2025-final.tlpdb.xz` and `2026-09-11.tlpdb.xz`. Historic databases are under
`tlpkg/texlive.tlpdb.xz` in the corresponding [dated tlnet trees](https://texlive.info/tlnet-archive/).
The distfiles directory must contain the annual source tarballs and the
six separately fetched Java libraries used by texlive-binextra.

```sh
python3 scripts/qa/texlive.py --distdir /var/cache/distfiles \
    /path/to/indexes/*.tlpdb.xz > ../texlive.tsv
```

The check covers TeX Live snapshot ebuilds across all USE branches. It
compares the filename, revision, archive type, size and Manifest SHA512
with the supplied indexes. The evidence column lists matching indexes.
A revision alone is insufficient because mirrors may repack an archive
without changing its name. For annual source archives the checker hashes
the local file against its Manifest. It verifies replacement JARs the same way. Unmatched, missing, unknown or
modified inputs fail the run.

This is an offline provenance check. A collection can contain thousands
of independent module revisions. Its collection revision cannot identify
a single Git commit for OSV. Keep those Git gaps visible. The compiled
components with reviewed source identities are tracked independently in
`scripts/nvchecker/security_sources.json`.

## TeX Live collection components

Run the collection audit after metadata preparation. The audit needs no
credentials.

```sh
python3 scripts/qa/texlive_components.py --output ../qa-reports --fetch --advisories
```

In `texlive-summary.json`, `unresolved_runtime_candidates` counts references
across collections. `distinct_unresolved_runtime_members` counts each
archive name, digest and member path combination once. Like `bin_targets`,
`unresolved_bin_targets` counts a target once per collection even when
several commands point to it. This count covers declared BINSCRIPTS
targets. Review custom launcher installation commands separately.

The scheduled workflow adds `--snapshot-issue`. When a snapshot changes,
the audit lists the affected inputs in `snapshot_drift`. A separate job
with issue write access updates the rolling `texlive-snapshot` issue on
`master`. A clean run closes the issue. Failed checks and missing reports
leave an existing issue open. Omit the option locally to treat snapshot
drift as an error.

During review the audit retains checks on unchanged collections. It
marks the inventory `partial` when some collections remain current or
`last-reviewed` when all are pending. It still queries the previous
source identities. Existing hits awaiting review stay visible as pending
and receive no mitigation credit for a changed snapshot. Lost collections,
changes to an unchanged PV's Manifest entries and new advisory matches
still fail the job.

The QA-only TLPDB downloads have their own DIST records in
`texlive.Manifest`. The URLs and fingerprints in `texlive_indexes.json`
bind each release to the set of collection PVs and their Manifest
entries, including size, BLAKE2B and SHA512. Revision bumps with the
same inputs preserve coverage. For each collection, hash the sorted DIST
lines for its selected TeX archives, one LF per line, using SHA256. Use
the field order in `texlive_snapshots.Snapshots.add`. List the archives
with reviewed identities under `reviewed`. Java replacement JARs have
separate pins in `texlive_mitigations.json`.

### Regenerating snapshot and Git digests

From the repository root, regenerate the metadata cache and prepare the
review inputs in a working branch. Keep each active label and its HTTPS
URL in `texlive_indexes.json`. When a snapshot moves, change its label
and URL, preserve the old package list for comparison and update the
corresponding DIST row in `texlive.Manifest` from the independently
verified `LABEL.tlpdb.xz`. Keep both labels if both remain in use.

Review the new upstream sources before editing mappings. For each Git
group supply the archive, repository, full commit, evidence and either
`paths` or `suffixes` with `exclude`. For a new group you can omit
`sha512`, `paths_sha256` and `contents_sha256`. An existing archive SHA512
must match. Update the script and Maven mappings separately if needed.

Place the pinned indexes and the original Git-mapped archives in the
directories below. The offline generator requires a new output directory.

```sh
pmaint regen "$PWD"
python3 scripts/qa/texlive_digests.py --index-dir ../indexes \
    --replay ../artifacts --output ../texlive-candidates
diff -u scripts/qa/texlive_indexes.json ../texlive-candidates/texlive_indexes.json
diff -u scripts/qa/texlive_git.json ../texlive-candidates/texlive_git.json
```

The candidates include the collection counts, Manifest fingerprints,
reviewed archive lists and Git member hashes. Compare the changes with
the previous commit, especially lost coverage and any new files selected
by suffix. A matching digest alone cannot establish the upstream commit.
After review, copy the approved files into `scripts/qa/` and run the full
replay below. Leave mitigation and advisory decisions to the normal audit.

### Scheduled reports and replay

The scheduled job downloads the indexes and uses reviewed mappings for
the matched archives.
It does not download and rebuild the full collections. The artifact includes

* `texlive-collections.tsv` and `texlive-components.tsv` for release,
  container, module, catalogue and coverage details
* `texlive-files.tsv.gz` for paths by run, documentation or source container,
  including separate classes for fonts, TeX inputs, scripts and libraries
* `texlive-executables.tsv` for declared launchers and other potential code,
  with unresolved command targets and libraries first. Each row includes the
  owning TeX Live module, revision and any CTAN catalogue information.
* `texlive-advisories.tsv` and `texlive-summary.json` for published matches
  and coverage totals

File classes are path-based estimates. Launcher declarations are checked
against the run files. A matching component establishes presence in the
payload. It does not show whether an installed program uses an affected
feature. Keep collection-level Git gaps open until a source mapping exists.

For offline replay, provide each pinned `LABEL.tlpdb.xz` in the index
directory, the original archives named in `texlive_sources.json`,
`texlive_git.json` and `texlive_maven.json` in the replay directory, and the Maven Central JARs
named `ARTIFACT-VERSION.jar` alongside them. Include the six replacement
JARs listed under `jars` in `texlive_mitigations.json`.

```sh
python3 scripts/qa/texlive_components.py --output ../qa-reports \
    --index-dir ../indexes --replay ../artifacts
```

Each group in `texlive_git.json` links reviewed files to one upstream commit.
Record the exact container SHA512 and select explicit paths or suffixes with
exclusions. Keep the TLPDB spelling, including `RELOC/`. Only archive lookup
strips that prefix. Verify each member against upstream before adding it.
Catalogue versions can disagree with the shipped bytes.

The path digest covers the sorted names. The content digest covers sorted
lines containing the member SHA256, two spaces and its name. For both digests,
join the entries with LF without a final newline, encode as UTF-8 and hash
with SHA256. The scheduled job checks the path set against the pinned index.
Replay also checks the contents and rejects missing or duplicate members.

Replay verifies member digests and compares embedded Maven metadata and
every ordinary base class with the corresponding artifact. It excludes
multi-release overrides, module descriptors and resources. Commons Math 1.0
in KetCindyPlugin lacks Maven metadata. Its explicit namespace requires
the exact complete set of 116 classes and a byte match for every class.
Keep checking metadata whenever present. The script
comparisons with upstream are recorded in the source registry. Add
`--advisories` to repeat the public OSV queries.

The source archives still contain the original Java classes. Keep their
advisory history in `texlive_review.json`. The updated binextra recipes
remove those classes and use private logging libraries or Gentoo Commons
packages. The report distinguishes archive matches, replacement artifacts
and the declared minimum Commons versions. It cannot determine the exact
Commons version installed on a user's system.

`texlive_mitigations.json` records the Java helper name, patch digest,
replacement artifact digests, minimum dependencies and removed components.
The audit checks the helper invocation and relevant replacement operations
for each binextra revision.
A Git commit can cover more code than a collection ships. For the two
TeX Live commits used for 21 linked scripts, the monitor labels the
pdfTeX and SyncTeX C source matches `outside-component` and counts them
separately. The review binds each advisory ID and commit to the exact
archive SHA512s, member paths and contents in `texlive_git.json`.
Changing the set of members or hashes reopens the matches. This review
does not extend to engines, JARs or any programs invoked by the scripts.

Only previously reviewed source matches with intact evidence are marked
`mitigated`. New or missing pairs, incomplete lookups, changed mitigation
evidence, lost mappings, unmatched archives or launcher targets and
reduced release coverage fail the check. Before updating the pins, repeat
the install for both years, verify removal of old classes and test the
launchers against the replacement libraries. A disappearing match alone
does not establish a fix.

## Offline npm builds

Generate the NPM_PACKAGES assignment from the actual release in WORKDIR.
Run the command from the overlay root, passing one npm CPU name per
supported build architecture. Hollama uses both x64 and arm64. Unsloth
Desktop uses x64 and its lockfile is under studio/frontend.

```sh
python3 scripts/qa/npm_deps.py --cpu x64 --cpu arm64 /path/to/package-lock.json
```

Replace the complete assignment before inheriting npm-offline, regenerate
the Manifest, then repeat with `--distdir /path/to/distfiles` to verify every
SHA512 digest. Inspect changes to the lockfile's licenses, Node requirements
and lifecycle scripts. Test with an empty build directory and npm cache.
Only optional packages incompatible with Linux or every selected CPU
are filtered. Bundled entries ship inside the parent tarball. Unsupported
sources and conflicting integrity pins need review before a bump.

Use `--cpu arm` for 32-bit ARM. For separately selectable frontends,
generate each lock's pins independently. Put shared pins in
`NPM_PACKAGES` and use `$(npm_offline_uris "${extra_pins}")` for the
additional entries under each USE flag. Ensure that selecting either
frontend pulls in the shared entries and disabling both pulls in none.

If the upstream build system runs npm itself, call `npm_offline_cache`
before it starts. This seeds the cache from the active distfiles without
installing dependencies. Keep the offline settings in each build phase
that runs npm. For a single direct install, use `npm_offline_ci`.
