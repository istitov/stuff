"""Regression cases for overlay retention rules."""

import unittest

from portage.versions import _pkg_str
from retention import audit


class RetentionTest(unittest.TestCase):
    def setUp(self):
        self.meta = {}

    def add(self, cp, *versions, slot="0", **fields):
        for version in versions:
            cpv = _pkg_str(f"{cp}-{version}", slot=slot, repo="stuff", eapi="8")
            self.meta[cpv] = {"EAPI": "8", **fields}

    def rows(self, *masks):
        return {r["package"] + "-" + r["version"]: r for r in audit(self.meta, masks)}

    def test_release_order_and_major_rollback(self):
        self.add(
            "cat/pkg", "1.1", "1.2", "2.10", "2.7", "2.8-r12", "2.8-r2", "2.9", "9999"
        )
        rows = self.rows()
        self.assertEqual(
            [r["version"] for r in rows.values() if r["reason"] == "Recent"],
            ["2.8-r12", "2.9", "2.10"],
        )
        self.assertEqual(rows["cat/pkg-1.2"]["reason"], "Major")
        self.assertEqual(rows["cat/pkg-2.8-r2"]["reason"], "Review")
        self.assertEqual(rows["cat/pkg-9999"]["reason"], "Live")

    def test_claude_code_tracks_only_latest_installer(self):
        self.add("dev-util/claude-code", "1.9", "2.1.354", "2.1.358", "2.1.358-r1")
        self.assertEqual(
            [row["reason"] for row in self.rows().values()],
            ["Review", "Review", "Review", "Recent"],
        )

    def test_integer_versions_and_zluda(self):
        self.add("sci-misc/llama-swap", "284", "285", "286", "287")
        self.add(
            "dev-util/zluda",
            "7_pre26",
            "7_pre27",
            "7_pre28",
            "7_pre29",
            PROPERTIES="live",
        )
        rows = self.rows()
        self.assertEqual(rows["sci-misc/llama-swap-284"]["reason"], "Review")
        self.assertEqual(rows["dev-util/zluda-7_pre26"]["reason"], "Manual")

    def test_unsloth_resolver_anchor_across_revisions(self):
        self.add("sci-ml/transformers", "5.24.1", "5.24.1-r1", "5.26", "5.27", "5.28")
        rows = self.rows()
        self.assertEqual(rows["sci-ml/transformers-5.24.1-r1"]["reason"], "Manual")
        self.assertEqual(rows["sci-ml/transformers-5.24.1"]["reason"], "Review")

    def test_tags_and_snapshots_have_separate_windows(self):
        self.add(
            "sci-misc/llama-cpp",
            "1.0",
            "1.1",
            "1.2",
            "1.3",
            "1.3_p10",
            "1.3_p11",
            "1.3_p12",
        )
        rows = self.rows()
        self.assertEqual(rows["sci-misc/llama-cpp-1.0"]["reason"], "Review")
        self.assertEqual(rows["sci-misc/llama-cpp-1.1"]["reason"], "Lifecycle")

    def test_masked_and_live_do_not_replace_capability(self):
        self.add("cat/pkg", "1.1", "1.4", "9999", IUSE="+old", KEYWORDS="amd64")
        self.add("cat/pkg", "1.2", "1.3", KEYWORDS="~amd64")
        rows = self.rows("=cat/pkg-1.4")
        self.assertEqual(rows["cat/pkg-1.4"]["masked_in_overlay"], "yes")
        self.assertEqual(rows["cat/pkg-1.1"]["reason"], "Capability")
        self.assertIn("USE old", rows["cat/pkg-1.1"]["evidence"])
        self.assertIn("keyword amd64", rows["cat/pkg-1.1"]["evidence"])

    def test_intersecting_bounds_and_conditional_dependency_closure(self):
        self.add("cat/lib", "1.0", "2.2", "2.3", "2.4")
        self.add("cat/lib", "2.1", IDEPEND="~cat/helper-1.0")
        self.add("cat/helper", "1.0-r1", "1.1", "1.2", "1.3")
        self.add("cat/app", "1", RDEPEND="gpu? ( >=cat/lib-2.0 <cat/lib-2.2 )")
        rows = self.rows()
        self.assertIn(" & ", rows["cat/lib-2.1"]["evidence"])
        self.assertEqual(rows["cat/helper-1.0-r1"]["reason"], "Dependency")

    def test_preserve_slot_and_ignore_blockers(self):
        self.add("cat/lib", "1.0", slot="1")
        self.add("cat/lib", "1.1", "1.2", "1.3", "1.4", slot="2")
        self.add("cat/app", "1", BDEPEND="!~cat/lib-1.1")
        rows = self.rows()
        self.assertEqual(rows["cat/lib-1.0"]["evidence"], "slot 1")
        self.assertEqual(rows["cat/lib-1.1"]["reason"], "Review")

    def test_avoid_masked_replacement_for_dependency(self):
        self.add("cat/lib", "1.1", "1.2", "1.3", "1.4")
        self.add("cat/app", "1", PDEPEND="<cat/lib-1.3")
        self.assertEqual(
            self.rows("=cat/lib-1.2")["cat/lib-1.1"]["reason"], "Dependency"
        )

    def test_comfyui_optional_chain(self):
        self.add(
            "media-gfx/comfyui",
            "1",
            DEPEND="gl? ( ~dev-python/comfyui-workflow-templates-1 )",
        )
        self.add(
            "dev-python/comfyui-workflow-templates",
            "1",
            RDEPEND="=dev-python/comfyui-workflow-templates-core-1.0",
        )
        self.add(
            "dev-python/comfyui-workflow-templates-core",
            "1.0",
            "1.1",
            "1.2",
            "1.3",
            "1.4",
        )
        rows = self.rows()
        self.assertEqual(
            rows["dev-python/comfyui-workflow-templates-core-1.0"]["comfyui_releases"],
            "1",
        )
        self.assertEqual(
            rows["dev-python/comfyui-workflow-templates-core-1.1"]["reason"],
            "Lifecycle",
        )


if __name__ == "__main__":
    unittest.main()
