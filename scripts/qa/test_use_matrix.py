"""Small synthetic package sets for USE matrix checks."""

import unittest

from portage.versions import _pkg_str
from use_matrix import check_direct, configurations


class MatrixTest(unittest.TestCase):
    def setUp(self):
        self.by_cp = {}

    def add(self, cpv, *, slot="0", iuse=""):
        pkg = _pkg_str(cpv, slot=slot, repo="gentoo", eapi="8")
        self.by_cp.setdefault(pkg.cp, []).append((pkg, {"IUSE": iuse}))

    def unmatched(self, deps, use=(), **fields):
        meta = {"EAPI": "8", "RDEPEND": deps, **fields}
        return check_direct(meta, use, lambda cp: self.by_cp.get(cp, []))[1]

    def test_select_one_backend_and_target(self):
        meta = {
            "EAPI": "8",
            "IUSE": "+openmp cuda rocm +amdgpu_targets_gfx1100 +amdgpu_targets_gfx1201 python_single_target_python3_13 python_single_target_python3_14",
            "REQUIRED_USE": "?? ( cuda rocm ) rocm? ( amdgpu_targets_gfx1100 ) ^^ ( python_single_target_python3_13 python_single_target_python3_14 )",
        }
        rows = list(configurations(meta))
        self.assertEqual(len(rows), 6)
        for backend, python, use, valid in rows:
            self.assertTrue(valid)
            self.assertIn("openmp", use)
            self.assertIn("python_single_target_" + python, use)
            self.assertEqual("amdgpu_targets_gfx1100" in use, backend == "rocm")
            self.assertNotIn("amdgpu_targets_gfx1201", use)

    def test_required_use_failure(self):
        rows = list(
            configurations(
                {
                    "EAPI": "8",
                    "IUSE": "cpu cuda vulkan",
                    "REQUIRED_USE": "cuda? ( vulkan )",
                }
            )
        )
        self.assertEqual([backend for backend, _, _, ok in rows if not ok], ["cuda"])

    def test_intersect_bounds_across_fields(self):
        self.add("cat/pkg-1")
        self.add("cat/pkg-4")
        self.assertTrue(self.unmatched("<cat/pkg-3", BDEPEND=">=cat/pkg-2"))
        self.add("cat/pkg-2")
        self.assertFalse(self.unmatched("<cat/pkg-3", BDEPEND=">=cat/pkg-2"))

    def test_conditional_and_slot(self):
        self.add("cat/gpu-1", slot="2")
        self.assertFalse(self.unmatched("cuda? ( cat/gpu:3 )"))
        self.assertTrue(self.unmatched("cuda? ( cat/gpu:3 )", ["cuda"]))
        self.assertFalse(self.unmatched("cuda? ( cat/gpu:2= )", ["cuda"]))

    def test_or_branches_and_surrounding_bounds(self):
        self.add("cat/a-1")
        self.add("cat/a-3")
        self.add("cat/b-1")
        deps = "|| ( ( cat/b cat/c ) >=cat/a-3 ) <cat/a-2"
        self.assertTrue(self.unmatched(deps))
        self.add("cat/c-1")
        self.assertFalse(self.unmatched(deps))

    def test_use_defaults_and_conflicts(self):
        self.add("cat/pkg-1", iuse="cuda")
        self.assertFalse(self.unmatched("cat/pkg[rocm(+),-cpu(-)]"))
        self.assertTrue(self.unmatched("cat/pkg[rocm(-)]"))
        self.assertTrue(self.unmatched("cat/pkg[cuda=] cat/pkg[cuda]", use=[]))
        self.assertFalse(self.unmatched("cat/pkg[cuda=] cat/pkg[cuda]", use=["cuda"]))


if __name__ == "__main__":
    unittest.main()
