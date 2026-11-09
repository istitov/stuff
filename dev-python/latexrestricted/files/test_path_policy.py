"""Regression checks for unsupported filesystem-mutating methods."""

from pathlib import Path

import pytest

from latexrestricted import SafeResolvedRestrictedPath


@pytest.mark.parametrize("method", ["move", "move_into", "copy", "copy_into"])
@pytest.mark.parametrize("target_type", [str, Path, SafeResolvedRestrictedPath])
def test_unchecked_operations_cannot_modify_files(tmp_path, method, target_type):
    source = tmp_path / "source.txt"
    source.write_text("original", encoding="utf-8")
    destination_dir = tmp_path / "outside"
    destination_dir.mkdir()
    destination = destination_dir / "destination.txt"
    if method.endswith("_into"):
        target = destination_dir
        destination = destination_dir / source.name
    else:
        target = destination
    restricted_source = SafeResolvedRestrictedPath(source)
    if not hasattr(restricted_source, method):
        # Older Python releases do not expose every pathlib method.
        assert not hasattr(Path, method)
        return
    with pytest.raises(NotImplementedError):
        getattr(restricted_source, method)(target_type(target))
    assert source.read_text(encoding="utf-8") == "original"
    assert not destination.exists()
