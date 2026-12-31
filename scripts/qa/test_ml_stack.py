"""Small regressions for shared vLLM dependencies, without a Portage installation."""

import unittest
from collections import defaultdict

from ml_stack import VLLM, check, configuration, satisfies
from portage.dep import Atom
from portage.versions import _pkg_str
from use_matrix import check_direct

SINGLE = "python_single_target_python3_14"
MULTI = "python_targets_python3_14"


def provider(name, flags="", deps="", **fields):
    cpv = _pkg_str(name, slot="0", repo="stuff", eapi="8")
    return cpv, dict(EAPI="8", IUSE=flags, RDEPEND=deps, **fields)


class StackTests(unittest.TestCase):
    def setUp(self):
        self.packages = defaultdict(list)

    def add(self, *args, **kwargs):
        pair = provider(*args, **kwargs)
        self.packages[pair[0].cp].append(pair)

    def solve(self, deps):
        root = provider("cat/root-1", SINGLE, deps)
        return check({"cat/root": root}, self.packages.__getitem__, "cpu", "python3_14")

    def test_transformers_tokenizers_conflict(self):
        self.add("sci-ml/tokenizers-0.23.3-r91", SINGLE)
        self.add("sci-ml/tokenizers-0.23.3-r1", MULTI)
        self.add("sci-ml/transformers-5.24.1", SINGLE, f"sci-ml/tokenizers[{SINGLE}]")
        self.add("sci-ml/transformers-5.25.1", SINGLE, f"sci-ml/tokenizers[{MULTI}]")
        deps = f"sci-ml/tokenizers[{SINGLE}] <sci-ml/transformers-5.26"
        meta = {"EAPI": "8", "RDEPEND": deps}
        self.assertFalse(check_direct(meta, {SINGLE}, self.packages.__getitem__)[1])
        self.assertIn("sci-ml/tokenizers", self.solve(deps)[1])
        selected, error = self.solve(deps.replace("5.26", "5.25"))
        self.assertFalse(error)
        self.assertEqual(selected["sci-ml/transformers"][0].version, "5.24.1")

    def test_amd64_source_triton(self):
        self.add("dev-python/xgrammar-1", SINGLE, "amd64? ( virtual/triton )")
        self.add(
            "virtual/triton-1", MULTI, "|| ( dev-python/triton dev-python/triton-bin )"
        )
        self.assertIn("dev-python/triton", self.solve("dev-python/xgrammar")[1])
        self.add("dev-python/triton-1", MULTI)
        selected, error = self.solve("dev-python/xgrammar")
        self.assertFalse(error)
        self.assertIn("dev-python/triton", selected)

    def test_cpu_fork_is_not_interchangeable_with_source_triton(self):
        self.add(
            "virtual/triton-3.8.0",
            "cpu " + MULTI,
            "cpu? ( dev-python/triton-cpu-bin ) !cpu? ( dev-python/triton )",
        )
        self.add("dev-python/triton-3.8.0", MULTI)
        self.assertIn("triton-cpu-bin", self.solve("virtual/triton[cpu]")[1])
        self.add("dev-python/triton-cpu-bin-3.8.0", MULTI)
        selected, error = self.solve("virtual/triton[cpu]")
        self.assertFalse(error)
        self.assertIn("dev-python/triton-cpu-bin", selected)
        self.assertNotIn("dev-python/triton", selected)
        self.assertIn("virtual/triton", self.solve("virtual/triton[-cpu]")[1])

    def test_build_and_runtime_intersection(self):
        self.add(
            "dev-python/numba-0.65",
            MULTI,
            "<dev-python/numpy-2.5",
            BDEPEND=">=dev-python/numpy-2",
        )
        deps = "dev-python/numba dev-python/numpy"
        for version in ("1.26", "2.6"):
            self.add(f"dev-python/numpy-{version}", MULTI)
        self.assertIn("dev-python/numpy", self.solve(deps)[1])
        self.add("dev-python/numpy-2.4.6", MULTI)
        selected, error = self.solve(deps)
        self.assertFalse(error)
        self.assertEqual(selected["dev-python/numpy"][0].version, "2.4.6")

    def test_python_and_backend_use(self):
        cpv, meta = provider(
            "cat/pkg-1",
            f"{SINGLE} cuda rocm +amdgpu_targets_gfx1100",
            REQUIRED_USE="?? ( cuda rocm )",
        )
        self.assertIsNone(configuration(cpv.cp, meta, "cpu", "python3_13"))
        use = configuration(cpv.cp, meta, "rocm", "python3_14")
        self.assertEqual(use, {SINGLE, "rocm", "amdgpu_targets_gfx1100"})
        self.assertFalse(satisfies(cpv, meta, use, [Atom("cat/pkg[cuda(+)]")]))
        self.assertTrue(satisfies(cpv, meta, use, [Atom("cat/pkg[rocm,missing(+)]")]))

    def test_vllm_contract(self):
        for deps, expected in [
            (
                f"sci-ml/torchaudio[{SINGLE}] ~sci-ml/pytorch-2.14 virtual/triton",
                "Triton",
            ),
            ("sci-ml/torchaudio ~sci-ml/pytorch-2.14", "TorchAudio"),
            (f"sci-ml/torchaudio[{SINGLE}] sci-ml/pytorch", "PyTorch"),
        ]:
            root = provider("dev-python/vllm-1", "cpu " + SINGLE, deps)
            _, problem = check(
                {VLLM: root}, self.packages.__getitem__, "cpu", "python3_14"
            )
            self.assertIn(expected, problem)
