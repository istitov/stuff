# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# @ECLASS: npm-offline.eclass
# @MAINTAINER:
# iohann.s.titov@gmail.com
# @SUPPORTED_EAPIS: 8
# @BLURB: Install npm lockfile dependencies from Portage distfiles
# @DESCRIPTION:
# Generate NPM_PACKAGES with scripts/qa/npm_deps.py. Inherit this eclass,
# include NPM_URIS in SRC_URI and depend on net-libs/nodejs[npm] at build
# time. Unpack only the application sources in src_unpack. Run npm_offline_ci
# in the directory containing the original package-lock.json.

case ${EAPI} in
	8) ;;
	*) die "${ECLASS}: unsupported EAPI ${EAPI}" ;;
esac

if [[ ! ${_NPM_OFFLINE_ECLASS} ]]; then
_NPM_OFFLINE_ECLASS=1

# @ECLASS_VARIABLE: NPM_PACKAGES
# @PRE_INHERIT
# @REQUIRED
# @DESCRIPTION:
# Whitespace-separated registry pins, e.g. react@19.2.5 @scope/pkg@1.2.3.

# @FUNCTION: npm_offline_uris
# @USAGE: "<pins>"
# @DESCRIPTION:
# Print SRC_URI entries for a list of name@version pins. Use this for
# additional lockfiles gated by separate USE flags.
npm_offline_uris() {
	local pin name version file
	for pin in ${1:?}; do
		name=${pin%@*}
		version=${pin##*@}
		file=${name#@}
		printf 'https://registry.npmjs.org/%s/-/%s-%s.tgz -> npm-%s-%s.tgz ' \
			"${name}" "${name##*/}" "${version}" "${file/\//+}" "${version}"
	done
}

# @ECLASS_VARIABLE: NPM_URIS
# @OUTPUT_VARIABLE
# @DESCRIPTION:
# Registry tarballs with scoped names preserved in flat distfile names.
NPM_URIS=$(npm_offline_uris "${NPM_PACKAGES:?}") || die

# @FUNCTION: npm_offline_cache
# @USAGE:
# @DESCRIPTION:
# Seed a private content-addressed cache in batches to bound open files.
# Call before a build system that invokes npm itself. Only include the
# archives selected by USE and keep subsequent npm commands offline.
npm_offline_cache() {
	local file
	local -a archives=()
	for file in ${A}; do
		[[ ${file} == npm-*.tgz ]] && archives+=( "${DISTDIR}/${file}" )
	done
	(( ${#archives[@]} )) || die "No npm distfiles in SRC_URI"

	export npm_config_cache="${T}/npm-cache" npm_config_offline=true
	# npm 11 can check for client updates even with --offline.
	export npm_config_update_notifier=false
	printf '%s\0' "${archives[@]}" |
		xargs -0 -n 64 npm cache add --offline --ignore-scripts ||
		die "Failed to cache npm distfiles"
}

# @FUNCTION: npm_offline_ci
# @USAGE: [npm ci options...]
# @DESCRIPTION:
# Prepare the cache and install using the original lockfile integrity hashes.
npm_offline_ci() {
	npm_offline_cache
	npm ci --offline --no-audit --no-fund "$@" || die "Offline npm install failed"
}

fi
