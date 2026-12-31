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
  The checker handles simple file additions and prepends in memory.
  Each version starts fresh. If a patch fails or its targets cannot
  be resolved, subsequent patches are checked against pristine sources and
  the detail column records the fallback. Other references, including
  `eapply` calls and dynamic arrays, get independent probes. The script
  does not run shell commands from ebuilds. Check USE guards, generated
  files, line endings and preparation steps before dropping a patch.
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
