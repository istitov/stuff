import gzip
import hashlib
import io
import json
import lzma
import shutil
import sys
import tarfile
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

import texlive_components as components
import texlive_digests as digests
from texlive_identities import (
    advisory_matches,
    compare_classes,
    fingerprint,
    git_members,
    registry,
)


class ComponentTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.label = "2025-final"
        self.path = self.root / (self.label + ".tlpdb.xz")
        self.digest = "a" * 128
        self.key = ("demo.r5.tar.xz", 10, self.digest)
        self.cpv = "dev-texlive/texlive-demo-2025_p12345"
        self.commands = {self.cpv: {"texmf-dist/scripts/run": ["run"]}}
        self.refs = {self.label: {self.key: {self.cpv}}}
        self.record = f"""name demo
revision 5
containersize 10
containerchecksum {self.digest}
doccontainersize 40
doccontainerchecksum {self.digest}
docfiles size=1
 RELOC/doc/demo.py details="sample"
runfiles size=1
 RELOC/scripts/run
 RELOC/tex/demo.sty
 RELOC/fonts/a.tfm
catalogue-version 1.0
"""
        data = lzma.compress(self.record.encode())
        self.path.write_bytes(data)
        self.pin = {
            self.label: {
                "tlpdb": (
                    len(data),
                    {
                        "SHA512": hashlib.sha512(data).hexdigest(),
                        "BLAKE2B": hashlib.blake2b(data).hexdigest(),
                    },
                ),
                "collections": 1,
                "references": 1,
                "bin_targets": 1,
            }
        }

    def collect(self, ids, groups=()):
        with patch.object(
            components, "inputs", return_value=(self.refs, self.commands)
        ):
            return components.collect(
                self.root, self.root, self.root, False, ids, self.pin, groups=groups
            )

    def test_snapshot_candidate_counts_revisions_once(self):
        rev = self.cpv + "-r1"
        versions = {self.cpv: "stamp", rev: "stamp"}
        commands = {v: self.commands[self.cpv] for v in versions}
        archives = {v: {(self.key[0], self.digest)} for v in versions}
        args = (commands, archives, archives[rev], "https://example.org/index")
        pin = digests.collection_pins(versions, *args)
        self.assertEqual(list(pin["packages"]), [self.cpv])
        for field in ("collections", "references", "bin_targets"):
            self.assertEqual(pin[field], 1)
        self.assertEqual(pin["packages"][self.cpv]["reviewed"], [self.key[0]])
        versions[rev] = "changed"
        with self.assertRaisesRegex(ValueError, "conflicting revisions"):
            digests.collection_pins(versions, *args)

    def test_snapshot_candidate_rejects_split_pv_and_lost_collection(self):
        pin = {"url": "https://example.org/index", "packages": {self.cpv: {}}}
        with self.assertRaisesRegex(ValueError, "multiple snapshots"):
            digests.check_labels(
                {"old": {self.cpv: "old"}, "new": {self.cpv + "-r1": "new"}},
                {"old": pin, "new": pin},
            )
        with self.assertRaisesRegex(ValueError, "lost collection"):
            digests.check_labels({"old": {}}, {"old": pin})
        with self.assertRaisesRegex(ValueError, "snapshot labels"):
            digests.check_labels({"new": {}}, {"old": pin})

    def test_digest_output_never_overwrites_reviewed_data(self):
        target = self.root / "texlive_git.json"
        target.write_text("reviewed")
        args = [
            "digests",
            "--output",
            str(self.root),
            "--index-dir",
            ".",
            "--replay",
            ".",
        ]
        with (
            patch.object(sys, "argv", args),
            patch.object(sys, "stderr", io.StringIO()),
            patch.object(digests, "generate", return_value={"git": []}),
            self.assertRaises(SystemExit) as error,
        ):
            digests.main()
        self.assertEqual(error.exception.code, 2)
        self.assertEqual(target.read_text(), "reviewed")

    def test_digest_write_failure_leaves_no_partial_output(self):
        target = self.root / "candidates"
        args = ["digests", "--output", str(target), "--index-dir", ".", "--replay", "."]
        original = Path.write_text

        def write(path, *args, **kwargs):
            if path.name == "texlive_git.json":
                raise OSError("no space")
            return original(path, *args, **kwargs)

        with (
            patch.object(sys, "argv", args),
            patch.object(sys, "stderr", io.StringIO()) as errors,
            patch.object(digests, "generate", return_value={"indexes": {}, "git": []}),
            patch.object(Path, "write_text", write),
            self.assertRaises(SystemExit),
        ):
            digests.main()
        self.assertIn("no space", errors.getvalue())
        self.assertEqual(list(self.root.iterdir()), [self.path])

    def test_scoped_git_members(self):
        path = "RELOC/scripts/run"
        pin = {
            "archive": self.key[0],
            "sha512": self.digest,
            "repository": "org/demo",
            "commit": "a" * 40,
            "paths": [path],
            "paths_sha256": fingerprint([path]),
            "contents_sha256": "b" * 64,
            "evidence": "release tree",
        }
        queries, summary = self.collect({}, [pin])
        self.assertEqual(
            queries["GIT", "org/demo", "a" * 40], {(self.cpv, self.key[0], path)}
        )
        self.assertEqual(summary["mapped_files"], 1)
        queue = (self.root / "texlive-executables.tsv").read_text()
        self.assertIn("GIT/org/demo/" + "a" * 40 + "\tdemo\t5\t\t1.0", queue)
        with self.assertRaisesRegex(ValueError, "Stale Git"):
            self.collect({}, [dict(pin, sha512="e" * 128)])
        with self.assertRaisesRegex(ValueError, "members changed"):
            self.collect({}, [dict(pin, paths=["RELOC/scripts/missing"])])

    def test_shared_runtime_member_counts_once_across_collections(self):
        other = "dev-texlive/texlive-other-2025_p12345"
        self.refs[self.label][self.key].add(other)
        self.commands[other] = {}
        self.commands[self.cpv]["texmf-dist/scripts/run"].append("alias")
        self.pin[self.label].update(collections=2, references=2)
        _, summary = self.collect({})
        self.assertEqual(summary["unresolved_runtime_candidates"], 2)
        self.assertEqual(summary["distinct_unresolved_runtime_members"], 1)
        self.assertEqual(summary["unresolved_bin_targets"], 1)

        self.commands[other] = {"texmf-dist/scripts/run": ["second"]}
        self.pin[self.label]["bin_targets"] = 2
        _, summary = self.collect({})
        self.assertEqual(summary["distinct_unresolved_runtime_members"], 1)
        self.assertEqual(summary["unresolved_bin_targets"], 2)

    def test_scoped_bindings_and_file_roles(self):
        identity = ("PyPI", "demo", "1")
        key = (self.key[0], self.digest, "RELOC/scripts/run")
        queries, summary = self.collect({key: [identity]})
        self.assertEqual(queries[identity], {(self.cpv, key[0], key[2])})
        self.assertEqual(summary["files"], 3)
        self.assertEqual(summary["bin_targets"], 1)
        self.assertEqual(summary["runtime_candidates"], 1)
        self.assertEqual(summary["distinct_unresolved_runtime_members"], 0)
        self.assertEqual(summary["unresolved_bin_targets"], 0)
        self.assertEqual(summary["tex_inputs"], 1)
        with gzip.open(self.root / "texlive-files.tsv.gz", "rt") as stream:
            files = stream.read()
        self.assertNotIn("demo.py", files)
        self.assertIn("demo.sty", files)
        self.assertIn("a.tfm", files)
        with self.assertRaisesRegex(ValueError, "Stale"):
            self.collect({(key[0], "f" * 128, key[2]): [identity]})

    def test_unmatched_and_repacked(self):
        for key in [(self.key[0], 10, "b" * 128), (self.key[0], 11, self.digest)]:
            with self.assertRaisesRegex(ValueError, "unmatched"):
                list(components.matched(self.record.splitlines(), {key: {self.cpv}}))
        self.path.write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError, "changed TLPDB"):
            self.collect({})

    def test_unknown_release_missing_index_or_lost_coverage(self):
        with self.assertRaisesRegex(ValueError, "Unreviewed"):
            components.load_index("2030-final", self.pin, self.root, False)
        with self.assertRaisesRegex(ValueError, "coverage fell"):
            components.check_coverage({}, {}, self.pin)
        self.commands[self.cpv] = {"texmf-dist/scripts/unknown": ["unknown"]}
        with self.assertRaisesRegex(ValueError, "BINSCRIPTS"):
            self.collect({})

    def test_classification(self):
        for path, kind in [
            ("RELOC/fonts/a.pl", "font-data"),
            ("RELOC/fonts/f.bin", "font-data"),
            ("RELOC/tex/p.sty", "tex-input"),
            ("scripts/run.sh", "script"),
            ("texmf-dist/scripts/abc", "script-candidate"),
            ("texmf-dist/scripts/webquiz/LICENCE", "data-or-other"),
            ("RELOC/scripts/licence-check", "script-candidate"),
            ("RELOC/scripts/LICENCE.lua", "script"),
            ("lib.pm", "library"),
            ("lib.so.1.1", "library"),
            ("main.jar", "library"),
            ("bin/linux/tool", "binary"),
            ("font.pfb", "font-data"),
            ("RELOC/fonts/a.tfm", "font-data"),
            ("RELOC/fonts/a.lua", "script"),
            ("RELOC/scripts/a.map", "data-or-other"),
        ]:
            self.assertEqual(components.classify(path), kind)

    def test_binlinks_and_nonliteral_rejection(self):
        result = components.launchers(
            'TEXLIVE_MODULE_BINSCRIPTS="s/Test.PL s/keep.sh"\n'
            'TEXLIVE_SCRIPTS_W_FILE_EXT="keep.sh"\nTEXLIVE_MODULE_BINLINKS="test:alias"'
        )
        self.assertEqual(
            result, {"s/Test.PL": ["test", "alias"], "s/keep.sh": ["keep.sh"]}
        )
        with self.assertRaises(ValueError):
            components.launchers('TEXLIVE_MODULE_BINSCRIPTS="$dynamic"')


def jar(files):
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w") as archive:
        for name, data in files.items():
            archive.writestr(name, data)
    stream.seek(0)
    return zipfile.ZipFile(stream)


class IdentityTests(unittest.TestCase):
    def test_pre_maven_jar_requires_full_namespace(self):
        classes = {"g/A.class": b"abc"}
        with jar(classes) as upstream, jar(classes) as legacy:
            with self.assertRaises(KeyError):
                compare_classes(legacy, upstream, "g:a", "1", 1)
            compare_classes(legacy, upstream, "g:a", "1", 1, "g/")
            with (
                jar({**classes, "g/B.class": b"x"}) as extra,
                self.assertRaisesRegex(ValueError, "namespace"),
            ):
                compare_classes(extra, upstream, "g:a", "1", 1, "g/")
            with (
                jar({"g/A.class": b"xyz"}) as changed,
                self.assertRaisesRegex(ValueError, "class mismatch"),
            ):
                compare_classes(changed, upstream, "g:a", "1", 1, "g/")
            props = {
                "META-INF/maven/g/a/pom.properties": b"groupId=g\nartifactId=a\nversion=2\n"
            }
            with (
                jar({**classes, **props}) as different,
                self.assertRaisesRegex(ValueError, "inconsistent pom"),
            ):
                compare_classes(different, upstream, "g:a", "1", 1, "g/")

    def test_group_replay_relocation_and_exclusions(self):
        name = "RELOC/scripts/a.lua"
        other = "RELOC/scripts/b.lua"
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            path = root / "demo.r42.tar.xz"
            with tarfile.open(path, "w:xz") as tar:
                member = tarfile.TarInfo("scripts/a.lua")
                member.size = 3
                tar.addfile(member, io.BytesIO(b"abc"))
            pin = {
                "archive": path.name,
                "sha512": hashlib.sha512(path.read_bytes()).hexdigest(),
                "repository": "org/demo",
                "commit": "a" * 40,
                "evidence": "exact match",
                "suffixes": [".lua"],
                "exclude": [other],
                "paths_sha256": fingerprint([name]),
                "contents_sha256": fingerprint(
                    [hashlib.sha256(b"abc").hexdigest() + "  " + name]
                ),
            }
            members = {path.name: (pin["sha512"], [name, other])}
            template = {k: v for k, v in pin.items() if "sha" not in k}
            self.assertEqual(digests.git_candidates([template], members, root), [pin])
            self.assertNotIn("sha512", template)
            with self.assertRaisesRegex(ValueError, "changed Git container"):
                digests.git_candidates([dict(pin, sha512="e" * 128)], members, root)
            with self.assertRaisesRegex(ValueError, "no matching Git"):
                digests.git_candidates([pin], {}, root)
            self.assertEqual(set(git_members([pin], [name, other], root)), {name})
            with self.assertRaisesRegex(ValueError, "members changed"):
                git_members([pin], [name, other, "c.lua"])
            with self.assertRaisesRegex(ValueError, "digest mismatch"):
                git_members([dict(pin, contents_sha256="f" * 64)], [name], root)
            with self.assertRaisesRegex(ValueError, "missing reviewed"):
                git_members(
                    [dict(pin, exclude=[name], paths_sha256=fingerprint([other]))],
                    [other],
                    root,
                )
            with self.assertRaisesRegex(ValueError, "ambiguous"):
                names = [name, "scripts/a.lua"]
                git_members([dict(pin, paths_sha256=fingerprint(names))], names, root)

    def test_version_and_bytes_are_both_required(self):
        props = {
            "META-INF/maven/g/a/pom.properties": "groupId=g\nartifactId=a\nversion=1\n"
        }
        with jar({"g/A.class": b"abc", "module-info.class": b"descriptor"}) as upstream:
            with jar({**props, "g/A.class": b"abc"}) as good:
                compare_classes(good, upstream, "g:a", "1", 1)
                with self.assertRaisesRegex(ValueError, "inconsistent"):
                    compare_classes(good, upstream, "g:a", "2", 1)
            with (
                jar({**props, "g/A.class": b"abd"}) as bad,
                self.assertRaisesRegex(ValueError, "mismatch"),
            ):
                compare_classes(bad, upstream, "g:a", "1", 1)

    def test_commit_and_package_queries(self):
        sha = "1" * 40
        git = ("GIT", "org/name", sha)
        mvn = ("Maven", "a:b", "2")

        def lookup(batch):
            self.assertEqual(
                batch,
                [
                    {"commit": sha},
                    {"package": {"ecosystem": "Maven", "name": "a:b"}, "version": "2"},
                ],
            )
            return [{}, {"vulns": [{"id": "GHSA-1"}]}]

        self.assertEqual(
            list(advisory_matches([mvn, git], lookup)), [(git, []), (mvn, ["GHSA-1"])]
        )
        for response in ([], [{"next_page_token": "next"}], [{"error": "unavailable"}]):
            with self.assertRaises(ValueError):
                list(advisory_matches([mvn], lambda _, data=response: data))
        with self.assertRaisesRegex(ValueError, "full commit"):
            registry(
                [{"ecosystem": "GIT", "version": "71902", "evidence": "revision"}], []
            )

    def test_report_keeps_known_hits_and_gates_new_hits(self):
        key = ("Maven", "a:b", "1")
        queries = {key: {("cpv", "archive", "path")}}
        known = {"Maven/a:b/1": ["OLD"]}
        with tempfile.TemporaryDirectory() as tmp:
            dest = Path(tmp)
            with patch.object(
                components, "advisory_matches", return_value=[(key, ["OLD", "NEW"])]
            ):
                summary = components.review(queries, dest, known, True)
                self.assertEqual(summary["new_pairs"], 1)
                self.assertEqual(summary["advisory_pairs"], 2)
                text = (dest / "texlive-advisories.tsv").read_text()
                self.assertIn("open\tOLD", text)
                self.assertIn("new\tNEW", text)
            with self.assertRaisesRegex(ValueError, "Lost OSV"):
                components.review({}, dest, known, False)

    def test_launcher_scope_binds_files_and_advisories(self):
        groups = [
            p for p in components.read("git")
            if p["repository"] == "TeX-Live/texlive-source"
        ]
        queries = {}
        for pin in groups:
            key = ("GIT", pin["repository"], pin["commit"])
            for path in pin["paths"]:
                queries.setdefault(key, set()).add(("cpv", pin["archive"], path))
        scope = components.launcher_scope(groups, queries)
        self.assertEqual(len(scope), 4)
        baseline = components.read("review")
        for key, identifier in scope:
            self.assertIn(identifier, baseline["/".join(key)])
        for field in ("commit", "sha512", "contents_sha256", "paths_sha256"):
            with self.subTest(field=field), patch.dict(groups[0], {field: "0" * len(groups[0][field])}):
                self.assertEqual(len(components.launcher_scope(groups, queries)), 2)
        key = next(iter(queries))
        for extra in (("app", "extra", "script"), ("last-reviewed", "archive", "")):
            changed = {**queries, key: queries[key] | {extra}}
            self.assertEqual(len(components.launcher_scope(groups, changed)), 2)

        ref = "/".join(key)
        hits = [(key, [baseline[ref][0], "FRESH"])]
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(components, "advisory_matches", return_value=hits),
        ):
            result = components.review(
                queries, Path(tmp), {ref: baseline[ref]}, True, outside=scope
            )
            self.assertEqual(result["outside_component_pairs"], 1)
            self.assertEqual(result["mitigated_pairs"], 0)
            self.assertEqual(result["new_pairs"], 1)
            self.assertEqual(result["missing_pairs"], 1)
            self.assertEqual(result["open_pairs"], 1)
            text = (Path(tmp) / "texlive-advisories.tsv").read_text()
            self.assertIn("outside-component", text)
            self.assertIn("new\tFRESH", text)
            offline = components.review(queries, Path(tmp), {}, False, outside=scope)
            self.assertEqual(offline["outside_component_pairs"], 0)

    def test_checked_in_mappings(self):
        mapping = registry(components.read("sources"), components.read("maven"))
        identities = {"/".join(i) for group in mapping.values() for i in group}
        identities.update(
            f"GIT/{p['repository']}/{p['commit']}" for p in components.read("git")
        )
        self.assertEqual(identities, set(components.read("review")))


class SnapshotTests(unittest.TestCase):
    def setUp(self):
        self.label = "2026-09-11"
        self.cpv = "dev-texlive/demo-2026_p10000"
        self.older = self.cpv.replace("2026", "2025")
        self.other = self.cpv.replace("demo", "other")

    def snapshot(self, entries):
        data = components.Snapshots()
        refs, commands = {}, {}
        for label, cpv, digest in entries:
            expected = {"demo": (4, {"BLAKE2B": digest * 128, "SHA512": "b" * 128})}
            data.add(label, cpv, {"demo"}, expected)
            refs.setdefault(label, {}).setdefault(("demo", 4, "b" * 128), set()).add(
                cpv
            )
            commands[cpv] = {"cmd": ["cmd"]}
        return data, (refs, commands)

    def pins(self, entries):
        data, _ = self.snapshot(entries)
        return {
            date: {
                "collections": len(rows),
                "references": len(rows),
                "bin_targets": len(rows),
                "packages": {
                    cpv: {
                        "containers_sha256": digest,
                        "bin_targets": 1,
                        "references": 1,
                        "reviewed": ["demo"],
                    }
                    for cpv, digest in rows.items()
                },
            }
            for date, rows in data.containers.items()
        }

    def test_manifest_sets_ignore_revisions_but_detect_repacking(self):
        entries = [(self.label, self.cpv, "a"), (self.label, self.other, "b")]
        pins = self.pins(entries)
        revised, prepared = self.snapshot(
            [(self.label, self.cpv + "-r3", "a"), entries[1]]
        )
        self.assertEqual(revised.review(pins), [])
        revised.partition(pins, prepared)
        repacked, prepared = self.snapshot(
            [(self.label, self.cpv + "1", "a"), (self.label, self.other, "c")]
        )
        self.assertTrue(repacked.review(pins))
        with self.assertRaisesRegex(ValueError, "Manifests changed"):
            repacked.partition(pins, prepared)

    def test_drift_never_hides_an_unrelated_missing_collection(self):
        old = ("2025-final", self.older, "a")
        newer = ("2026-12-31", self.cpv + "1", "c")
        pins = self.pins([old, (self.label, self.cpv, "b")])
        for entries in [[newer], [old, ("2026-12-31", self.other, "c")]]:
            data, prepared = self.snapshot(entries)
            self.assertTrue(data.review(pins))
            with self.assertRaisesRegex(ValueError, "lost collection"):
                data.partition(pins, prepared)
        data, prepared = self.snapshot([old, newer])
        current, limits, active, deferred = data.partition(pins, prepared)
        self.assertEqual(set(limits), {"2025-final"})
        self.assertEqual(set(current[1]), {self.older})
        self.assertEqual(active & deferred, {"demo"})
        # The older label must still pass its launcher coverage floor.
        prepared[1][self.older] = {}
        with self.assertRaisesRegex(ValueError, "bin_targets"):
            data.partition(pins, prepared)

    def test_partial_label_keeps_unchanged_packages(self):
        pins = self.pins([(self.label, self.cpv, "a"), (self.label, self.other, "b")])
        data, prepared = self.snapshot(
            [(self.label, self.cpv + "1", "a"), (self.label, self.other, "b")]
        )
        current, limits, _, _ = data.partition(pins, prepared)
        self.assertEqual(set(current[1]), {self.other})
        self.assertEqual(limits[self.label]["collections"], 1)
        self.assertEqual(limits[self.label]["bin_targets"], 1)

    def test_snapshot_drift_does_not_hide_advisory_or_mitigation_failures(self):
        data = components.read("review")
        with tempfile.TemporaryDirectory() as tmp:
            args = ["texlive_components.py", "--output", tmp, "--advisories"]
            for issue, failure, new, result in (
                (False, False, False, 1),
                (True, False, False, 0),
                (True, True, False, 1),
                (True, False, True, 1),
            ):

                def advisories(queries, new=new):
                    self.assertTrue(set(data) <= {"/".join(key) for key in queries})
                    for key in queries:
                        yield (
                            key,
                            data.get("/".join(key), []) + (["new"] if new else []),
                        )

                with (
                    self.subTest(issue=issue, failure=failure, new=new),
                    patch.object(
                        sys, "argv", args + (["--snapshot-issue"] if issue else [])
                    ),
                    patch.object(components, "inputs", return_value=({}, {})),
                    patch.object(
                        components.Snapshots,
                        "partition",
                        return_value=(
                            ({}, {}),
                            {},
                            set(),
                            {
                                a
                                for p in components.read("indexes").values()
                                for cpv in p["packages"].values()
                                for a in cpv.get("reviewed", ())
                            },
                        ),
                    ),
                    patch.object(
                        components.Snapshots,
                        "review",
                        return_value=["unexpected snapshot"],
                    ),
                    patch.object(
                        components,
                        "audit",
                        return_value=(set(), {}, ["broken"] if failure else []),
                    ),
                    patch.object(
                        components, "advisory_matches", side_effect=advisories
                    ),
                    patch("builtins.print"),
                ):
                    self.assertEqual(components.main(), result)
                    report = json.loads(
                        (Path(tmp) / "texlive-summary.json").read_text()
                    )
                    self.assertEqual(report["snapshot_drift"], ["unexpected snapshot"])
                    self.assertEqual(report["mitigated_pairs"], 0)
                    self.assertEqual(report["inventory"], "last-reviewed")


class MitigationTests(unittest.TestCase):
    def test_exact_reviewed_inputs(self):
        from collections import defaultdict

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            pins = components.read("mitigations")
            package = components.HERE.parents[1] / "dev-texlive/texlive-binextra"
            local = root / package.name
            (local / "files").mkdir(parents=True)
            helper = local / "files" / pins["helper"]
            pef = local / "files" / pins["patch"]
            recipe = local / "texlive-binextra-2025_p75830-r99.ebuild"
            shutil.copyfile(next(package.glob("*.ebuild")), recipe)
            for file in helper, pef:
                shutil.copyfile(package / "files" / file.name, file)
            jar = "demo-2.jar"
            (root / jar).write_bytes(b"jar")
            digest = hashlib.sha512(b"jar").hexdigest()
            blake = hashlib.blake2b(b"jar").hexdigest()
            pins = {
                **pins,
                "central": "https://example.invalid",
                "jars": {
                    "group:demo": {
                        "version": "2",
                        "sha512": digest,
                        "blake2b": blake,
                        "size": 3,
                    }
                },
                "minimum": {"commons-io:commons-io": "2"},
                "remove": {"group:demo/1": "old.jar"},
            }
            meta = {
                "SRC_URI": pins["central"] + "/group/demo/2/" + jar,
                "RDEPEND": ">=dev-java/commons-io-2:0",
                "BDEPEND": "app-arch/zip app-arch/unzip",
            }
            expected = {jar: (3, {"SHA512": digest, "BLAKE2B": blake})}
            offers = {"app": (recipe, meta, expected)}
            old = ("Maven", "group:demo", "1")

            def check():
                queries = defaultdict(set, {old: {("app", "old", "old.jar")}})
                return components.audit(offers, queries, pins, root)

            verified, kinds, errors = check()
            self.assertEqual(verified, {old})
            self.assertEqual(set(kinds.values()), {"replacement", "minimum"})
            self.assertFalse(errors)
            for name in meta:
                with self.subTest(field=name), patch.dict(meta, {name: ""}):
                    verified, kinds, errors = check()
                    self.assertFalse(verified)
                    self.assertTrue(errors)
                    self.assertEqual(set(kinds.values()), {"replacement", "minimum"})
            for file in recipe, helper:
                file.write_text("# comment only\\n" + file.read_text())
                self.assertEqual(check()[0], {old})
            with patch.dict(expected[jar][1], {"BLAKE2B": "0" * 128}):
                self.assertFalse(check()[0])
            for file in recipe, helper, pef, root / jar:
                data = file.read_bytes()
                file.write_bytes(b"bad")
                self.assertFalse(check()[0])
                file.write_bytes(data)
            for file, command in ((recipe, "source "), (helper, "zip -qd arara/")):
                original = file.read_text()
                file.write_text(original.replace(command, "use optional && " + command))
                self.assertFalse(check()[0])
                file.write_text(original)
            pins["remove"]["group:demo/1"] = "other.jar"
            self.assertFalse(check()[0])

    def test_source_history_and_replacement_hits(self):
        old = ("Maven", "a:b", "1")
        new = ("Maven", "a:b", "2")
        queries = {k: {("app", "archive", "path")} for k in (old, new)}
        hits = [(old, ["KNOWN", "FRESH"]), (new, ["ALERT"])]
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(components, "advisory_matches", return_value=hits),
        ):
            result = components.review(
                queries,
                Path(tmp),
                {"Maven/a:b/1": ["KNOWN", "GONE"]},
                True,
                {old},
                {new: "replacement"},
            )
            self.assertEqual(result["source_pairs"], 2)
            self.assertEqual(result["mitigated_pairs"], 1)
            self.assertEqual(result["open_pairs"], 2)
            self.assertEqual(result["missing_pairs"], 1)
            self.assertEqual(result["new_pairs"], 2)
            text = (Path(tmp) / "texlive-advisories.tsv").read_text()
            self.assertIn("mitigated\tKNOWN", text)
            self.assertIn("new\tFRESH", text)
            self.assertIn("new\tALERT", text)
            self.assertIn("no-longer-returned\tGONE", text)
