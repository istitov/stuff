"""Offline checks for the scheduled independent Portage run."""

import io
import json
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest.mock import patch

import portage_plans as plans
import stage_signatures as signing
from portage.exception import InvalidDependString
from portage.versions import _pkg_str

FLAGS = [f"amdgpu_targets_gfx{n}" for n in range(1100, 1117)]
DEPS = ",".join(f"{flag}(-)?" for flag in FLAGS)
CPV = _pkg_str("dev-python/vllm-1.0-r7")
META = {
    "IUSE": "cpu cuda rocm " + " ".join(FLAGS),
    "RDEPEND": f"rocm? ( >=sci-ml/caffe2-2:=[rocm,{DEPS}] )",
    "KEYWORDS": "~amd64",
}
NOTICE = json.dumps(
    {
        "__class__": "UncheckableDep",
        "category": "dev-python",
        "package": "vllm",
        "version": "1.0-r7",
        "attr": "rdepend",
    }
)
PLAN = """[ebuild  N     ] sci-ml/caffe2-2.1:0/2::stuff USE="rocm" AMDGPU_TARGETS="gfx1100 -gfx1101"
[ebuild  N     ] dev-python/vllm-1.0-r7::stuff USE="rocm -cuda -cpu" AMDGPU_TARGETS="gfx1100 -gfx1101"
Total: 2 packages (2 new)
"""


def cases(meta=META):
    return plans.targets([(CPV, None, meta)], [NOTICE])


class PlanTests(unittest.TestCase):
    def test_limit_applies_per_atom(self):
        expr = META["RDEPEND"]
        self.assertFalse(plans.large_atoms(expr.replace(FLAGS[0] + "(-)?,", "")))
        self.assertFalse(plans.large_atoms(expr, {"cuda"}))
        self.assertEqual(plans.large_atoms(expr), plans.large_atoms(expr, {"rocm"}))
        self.assertEqual(
            {c[3] for c in cases()}, {"default", "cpu", "cuda", "rocm", "gfx1100"}
        )
        self.assertIn("virtual/triton cpu", plans.configuration(CPV.cp, "cpu"))

    def test_unmatched_and_duplicate_notices(self):
        for notices in (
            [],
            [NOTICE, NOTICE],
            [NOTICE.replace("rdepend", "depend")],
            [NOTICE.replace("1.0-r7", "1.0-r8")],
        ):
            with self.subTest(notices=notices), self.assertRaises(ValueError):
                plans.targets([(CPV, None, META)], notices)
        with self.assertRaises(ValueError):
            plans.targets([], [])

    def test_changed_forwarding_requires_review(self):
        for meta in (
            {"BDEPEND": META["RDEPEND"]},
            {"IUSE": META["IUSE"] + " amdgpu_targets_gfx1117"},
            {"RDEPEND": META["RDEPEND"].replace("caffe2", "other")},
        ):
            with self.subTest(meta=meta), self.assertRaises(ValueError):
                cases(META | meta)

    def test_two_fields_per_cpp_recipe(self):
        cpv = _pkg_str("sci-misc/llama-cpp-9999")
        expr = f"rocm? ( sci-libs/hipBLAS[{DEPS}] sci-libs/rocBLAS[{DEPS}] )"
        meta = META | {"DEPEND": expr, "RDEPEND": expr, "KEYWORDS": ""}
        line = (
            NOTICE.replace("dev-python", "sci-misc")
            .replace("vllm", "llama-cpp")
            .replace("1.0-r7", "9999")
        )
        notices = [line, line.replace("rdepend", "depend")]
        result = plans.targets([(cpv, None, meta)], notices)
        self.assertEqual(len(result), 4)
        self.assertEqual(set(result[0][2]), {"DEPEND", "RDEPEND"})
        with self.assertRaises(ValueError):
            plans.targets([(cpv, None, meta)], notices[:1])

    def test_require_exact_target_and_activated_provider(self):
        case = next(c for c in cases() if c[3] == "gfx1100")
        self.assertEqual(plans.verify(case, PLAN), (2, FLAGS[0], "sci-ml/caffe2-2.1"))
        for old, new in (
            ("1.0-r7::stuff", "1.0-r7::gentoo"),
            ("1.0-r7", "1.0-r8"),
            ("caffe2-2.1", "caffe2-1.0"),
            ("gfx1100", "-gfx1100"),
            ("rocm -cuda", "-rocm cuda"),
            ("Total: 2", "Total: 3"),
        ):
            with self.subTest(old=old), self.assertRaises(ValueError):
                plans.verify(case, PLAN.replace(old, new, 1))
        with self.assertRaisesRegex(ValueError, "untested conditions"):
            plans.verify(
                (
                    CPV,
                    {"RDEPEND": META["RDEPEND"].replace("rocm?", "cuda?")},
                    case[2],
                    "rocm",
                ),
                PLAN,
            )

    def test_isolation_and_redaction(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(plans.subprocess, "run") as call,
        ):
            root = Path(tmp)
            call.return_value = subprocess.CompletedProcess(
                [], 0, PLAN, "https://example.invalid/path\nnext"
            )
            case = next(c for c in cases() if c[3] == "gfx1100")
            self.assertEqual(plans.run(case, root, root, root)[3], "ok")
            cmd = call.call_args.args[0]
            self.assertIn("--pretend", cmd)
            self.assertIn("--autounmask=n", cmd)
            self.assertEqual(cmd[-1], "=dev-python/vllm-1.0-r7::stuff")
            self.assertNotIn("PYTHONPATH", call.call_args.kwargs["env"])
            self.assertIn("[remote]\nnext", next(root.glob("*.log")).read_text())

    def test_no_silent_success_on_failure_timeout_or_empty_plan(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(plans.subprocess, "run") as call,
            redirect_stderr(io.StringIO()),
        ):
            root = Path(tmp)
            call.side_effect = [
                subprocess.CompletedProcess([], 1, PLAN, ""),
                subprocess.TimeoutExpired(
                    "emerge",
                    180,
                    output=b"partial \xff",
                    stderr=b"https://example.invalid/path\nerror",
                ),
                subprocess.CompletedProcess([], 0, "", ""),
            ]
            for case in cases()[:3]:
                self.assertEqual(plans.run(case, root, root, root)[3], "failed")
            log = next(root.glob("*.cuda.log")).read_text()
            self.assertIn("partial", log)
            self.assertIn("[remote]\nerror", log)
            self.assertIn("emerge timed out", log)

    def test_portage_exception_fails_only_the_current_row(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(
                plans.subprocess,
                "run",
                return_value=subprocess.CompletedProcess([], 0, PLAN, ""),
            ),
            patch.object(
                plans,
                "verify",
                side_effect=[InvalidDependString("bad deps"), (2, "", "")],
            ),
            redirect_stderr(io.StringIO()),
        ):
            root = Path(tmp)
            self.assertEqual(
                [plans.run(case, root, root, root)[3] for case in cases()[:2]],
                ["failed", "ok"],
            )

    def test_failed_plan_fails_job_and_results_are_never_reused(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "notices").write_text(NOTICE)
            args = [
                "plans",
                "--gentoo",
                tmp,
                "--notices",
                str(root / "notices"),
                "--output",
                str(root / "out"),
                "--jobs",
                "1",
            ]
            with (
                patch.object(sys, "argv", args),
                patch.object(plans, "check_prefix"),
                patch.object(plans, "inventory", return_value=[(CPV, None, META)]),
                patch.object(
                    plans,
                    "run",
                    side_effect=lambda c, *_: [
                        str(CPV),
                        c[3],
                        "RDEPEND",
                        "failed" if c[3] == "cuda" else "ok",
                    ],
                ),
                redirect_stdout(io.StringIO()),
            ):
                self.assertEqual(plans.main(), 1)
                self.assertEqual(
                    len((root / "out/results.tsv").read_text().splitlines()), 6
                )
                with self.assertRaises(FileExistsError):
                    plans.main()


class StageTests(unittest.TestCase):
    now = 1798826465
    status = (
        "[GNUPG:] GOODSIG 2C44695DB9F6043D Gentoo Linux Release Engineering\n"
        f"[GNUPG:] VALIDSIG {signing.SIGNER} 2027-01-01 {now} 0 4 0 1 8 01 {signing.PRIMARY}\n"
    )
    index = (
        "# ts=1798826400\n"
        "20261231T001550Z/stage3-amd64-openrc-20261231T001550Z.tar.xz 277937180\n"
    )

    def test_only_one_current_weekly_signature(self):
        for index in (True, False):
            signing.check_status(self.status, self.now, index=index)
            for bad in (
                "",
                self.status * 2,
                self.status.replace(signing.PRIMARY, "0" * 40),
                self.status.replace(signing.SIGNER, "0" * 40),
                self.status + "[GNUPG:] REVKEYSIG key\n",
                self.status + "[GNUPG:] EXPKEYSIG key\n",
            ):
                with self.subTest(index=index, bad=bad), self.assertRaises(ValueError):
                    signing.check_status(bad, self.now, index=index)
            for age in (-301, (3 if index else 14) * signing.DAY + 1):
                with self.assertRaises(ValueError):
                    signing.check_status(self.status, self.now + age, index=index)

    def test_signed_index_and_stage_age(self):
        self.assertEqual(
            signing.stage_info(self.index, self.now), ("20261231T001550Z", 277937180)
        )
        for bad in (
            self.index.replace("20261231", "20261001"),
            self.index.replace("20261231", "20270102"),
            self.index.replace("20261231", "20261230", 1),
            self.index.replace("1798826400", "1700000000"),
            self.index.replace("1798826400", "1800000000"),
            self.index.replace("277937180", "800000000"),
            self.index * 2,
        ):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                signing.stage_info(bad, self.now)
