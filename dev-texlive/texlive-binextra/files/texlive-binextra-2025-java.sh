# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# Called by src_prepare in texmf-dist/scripts. Keep java -jar working even
# outside the shell launchers. arara has duplicate service entries which
# jar ufm rejects, so replace only the manifest with Info-ZIP.
binextra_classpath() {
	local jar=${PWD}/$1 entry
	shift
	local manifest=${T}/META-INF/MANIFEST.MF
	mkdir -p "${T}/META-INF" || die
	unzip -p "${jar}" META-INF/MANIFEST.MF > "${manifest}" || die
	grep -q '^Main-Class: ' "${manifest}" || die
	grep -q '^Class-Path: ' "${manifest}" && die "Unexpected class path in ${jar}"
	sed -i '/^\r\?$/d' "${manifest}" || die
	# Wrap at JAR entry boundaries. The first space marks continuation.
	printf 'Class-Path: %s\r\n' "$1" >> "${manifest}" || die
	shift
	for entry in "$@"; do
		printf '  %s\r\n' "${entry}" >> "${manifest}" || die
	done
	printf '\r\n' >> "${manifest}" || die
	( cd "${T}" && zip -qX "${jar}" META-INF/MANIFEST.MF ) || die
}

# Replace all three Log4j modules together, including versioned classes,
# providers and the plugin cache. Preserve arara's own logging configuration.
zip -qd arara/arara.jar 'org/apache/logging/*' \
	'META-INF/versions/*/org/apache/logging/*' \
	'META-INF/maven/org.apache.logging.log4j/*' \
	'META-INF/org/apache/logging/log4j/*' \
	'META-INF/native-image/org.apache.logging.log4j/*' \
	'META-INF/services/org.apache.logging.log4j.*' \
	'META-INF/services/javax.annotation.processing.Processor' \
	'META-INF/services/org.slf4j.spi.SLF4JServiceProvider' \
	'Log4j-*.xsd' 'Log4j-events.dtd' 'Log4j-charsets.properties' || die
local -a libs=( log4j-{api,core,slf4j2-impl}-"${LOG4J_V}".jar )
local lib
for lib in "${libs[@]}"; do
	cp "${DISTDIR}/${lib}" arara/ || die
done
binextra_classpath arara/arara.jar "${libs[@]}"

# Both programs need Commons Lang. Only latex2nemeth ships Commons IO
# classes. Use Gentoo's slot 0 libraries via paths relative to each JAR.
local app lang=../../../commons-lang/lib/commons-lang.jar
for app in latex2nemeth texplate; do
	zip -qd "${app}/${app}.jar" 'org/apache/commons/lang3/*' \
		'META-INF/maven/org.apache.commons/commons-lang3/*' \
		'META-INF/maven/commons-io/*' || die
done
zip -qd latex2nemeth/latex2nemeth.jar 'org/apache/commons/io/*' || die
binextra_classpath latex2nemeth/latex2nemeth.jar "${lang}" ../../../commons-io/lib/commons-io.jar
binextra_classpath texplate/texplate.jar "${lang}"

# TLCockpit 1.2 uses spray-json. Its unused json4s/Jackson stack and old
# logging implementation are bundled twice. The maintained Logback needs
# Java 11, as does the JavaFX bundled in the main JAR. Verified 2026-12-31.
rm tlcockpit/tlcockpit-jdk8.jar || die
# JAVA_TOOL_OPTIONS can print a banner before the actual version.
sed -i '/^javaVersion=/,/^esac/c\
javaVersion=$(java -version 2>\&1)\
if [[ ! $javaVersion =~ version[[:space:]]+\\"([0-9]+) ]] || (( BASH_REMATCH[1] < 11 )); then\
  echo "TLCockpit requires Java 11 or later" >\&2\
  exit 1\
fi\
jar=tlcockpit.jar' tlcockpit/tlcockpit.sh || die
zip -qd tlcockpit/tlcockpit.jar 'com/fasterxml/*' 'org/json4s/*' \
	'ch/qos/logback/*' 'org/slf4j/*' 'META-INF/maven/com.fasterxml.*' \
	'META-INF/maven/ch.qos.logback/*' 'META-INF/maven/org.slf4j/*' \
	'META-INF/services/com.fasterxml.*' \
	'META-INF/services/javax.servlet.ServletContainerInitializer' || die
libs=( logback-{classic,core}-"${LOGBACK_V}".jar "slf4j-api-${SLF4J_V}.jar" )
for lib in "${libs[@]}"; do
	cp "${DISTDIR}/${lib}" tlcockpit/ || die
done
binextra_classpath tlcockpit/tlcockpit.jar "${libs[@]}"
