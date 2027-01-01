"""Offline MetaCPAN and DIST_VERSION checks."""

import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from cpan_history import identity, versions


def release(version="1.00", **fields):
    return {"_source": {
        "distribution": "Test-Dist", "authorized": True, "maturity": "released",
        "status": "cpan", "version": version, "version_numified": 1, **fields,
    }}


def response(*rows, **extra):
    return json.dumps({"hits": {"total": len(rows), "hits": rows}, **extra}).encode()


class HistoryTests(unittest.TestCase):
    def test_exact_authorized_releases(self):
        get = Mock(return_value=response(
            release("v0.0.3", status="backpan"), release("1.0"), release("1.00"),
            release("1.00"), release("1.20", status="latest"),
            release("1.20_001"), release("1.21", maturity="developer"),
            release("9.00", authorized=False),
        ))
        self.assertEqual(versions("Test-Dist", get), {"v0.0.3", "1.0", "1.00", "1.20"})
        get.assert_called_once_with(
            "https://fastapi.metacpan.org/v1/release/_search"
            "?q=distribution:Test-Dist&size=500"
            "&_source=version,maturity,distribution,status,authorized,version_numified"
        )

    def test_requires_complete_history(self):
        def result(total):
            return response(hits={"total": total, "hits": [release()]})

        self.assertEqual(versions("Test-Dist", lambda _: result({"value": 1, "relation": "eq"})),
                         {"1.00"})
        for data in (
            b"[]", b"{}", b"invalid", response(), response(release(), timed_out=True),
            response(release(), _shards={"failed": 1}), result(None), result(True),
            result(501), result({"value": 1, "relation": "gte"}),
            response(release("1.02_1")), response(release(authorized=False)),
        ):
            with self.subTest(data=data), self.assertRaises(ValueError):
                versions("Test-Dist", Mock(return_value=data))

    def test_invalid_row_cannot_leave_a_partial_result(self):
        for row in (
            None, {}, {"_source": {}}, release(authorized="false"), release(authorized=1),
            release(maturity=None), release(maturity="unknown"), release(1.0),
            release(""), release("not-a-version"), release(distribution="Other"),
        ):
            with self.subTest(row=row), self.assertRaises(ValueError):
                versions("Test-Dist", Mock(return_value=response(release(), row)))

    def test_invalid_distribution(self):
        get = Mock()
        with self.assertRaises(ValueError):
            versions("Test&size=1", get)
        get.assert_not_called()


class IdentityTests(unittest.TestCase):
    def parse(self, text):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "Test-Dist-1.260.0-r1.ebuild"
            path.write_text(text)
            return identity(path, "1.260.0-r1")

    def test_exact_identity(self):
        for rhs, expected in (
            ("1.26", "1.26"), ('"1.00"', "1.00"), ("'v0.0.3'", "v0.0.3"),
            ("${PV}", "1.260.0"), ('"${PV}"', "1.260.0"),
        ):
            with self.subTest(rhs=rhs):
                self.assertEqual(self.parse(f"# DIST_VERSION=2\nDIST_VERSION={rhs} # ok"), expected)

    def test_no_inferred_identity(self):
        for text in (
            "inherit perl-module", "DIST_VERSION=1.2_3", "DIST_VERSION='${PV}'",
            "DIST_VERSION=${PV%.0}", "DIST_VERSION=$(false)", "DIST_VERSION+=1",
            "DIST_VERSION=1\nDIST_VERSION=2", "if true; then DIST_VERSION=1; fi",
            "DIST_VERSION=1\nuse test && DIST_VERSION=2", "f() { DIST_VERSION=1; }",
        ):
            with self.subTest(text=text):
                self.assertIsNone(self.parse(text))
