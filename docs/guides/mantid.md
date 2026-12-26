# Mantid Workbench and Python

The overlay installs `sci-physics/mantid` under `/opt/mantid` so its
instruments, plugins and scripts stay together. After installation, start
a new login shell to load the paths from `/etc/env.d/99mantid`.

## Start Workbench

On Mantid 7, run `mantidworkbench` or select **Mantid Workbench** from the
desktop menu. On the packaged 6.16 releases, use the standalone launcher.

```bash title="user $"
/opt/mantid/bin/launch_mantidworkbench.standalone
```

The launcher prepares the Python search path and selects the Qt binding
that matches the build. If direct invocation of `/opt/mantid/bin/workbench`
fails with a missing `mantidqt._commonqt5` or `_commonqt6` module, unset any
`QT_API` exported in your shell and retry through the launcher; the launcher
only sets `QT_API` when it is not already set.

## Run Python scripts

Use `mantidpython analysis.py` for a script or `mantidpython` for an
interactive session. To check which installation Python sees, run

```bash title="user $"
mantidpython -c 'import mantid; print(mantid.__file__)'
```

The wrapper adds Mantid's modules to the system interpreter for that
process only. Use it instead of exporting `PYTHONPATH` globally, which can
affect unrelated Python programs and package builds.
