from openfile import openfile
import pytest


@pytest.mark.parametrize("name", ["output.txt", "nested/dir/output.txt.gz"])
def test_create_and_append(tmp_path, monkeypatch, name):
    monkeypatch.chdir(tmp_path)
    for mode, data in [("wt", "first"), ("at", " second")]:
        with openfile(name, mode, makedirs=True) as stream:
            stream.write(data)
    with openfile(name) as stream:
        assert stream.read() == "first second"
