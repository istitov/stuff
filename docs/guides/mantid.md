# Mantid Workbench and Python

The overlay installs `sci-physics/mantid` under `/opt/mantid` so its
instruments, plugins and scripts stay together. After installation, start
a new login shell to load the paths from `/etc/env.d/99mantid`.

## Check the dependency plan

These settings resolved Mantid 7.0.0.1 with Qt6 and 6.16.1.1-r4 with
Qt5 on the amd64 23.0 desktop profile with testing keywords and Python
3.14 on 1 January 2027. Compare them with your current settings before
changing any shared library flags.

```text title="/etc/portage/package.use/mantid"
dev-libs/boost python
dev-python/qtpy svg
sci-libs/hdf5 cxx threads unsupported
sci-libs/spglib python
sci-libs/vtk python
```

Mantid needs the C++ interface and thread-safe reads from HDF5. Gentoo
requires the `unsupported` flag to allow this combination. Check what
else uses HDF5 on your system before enabling it.

For the older [Qt5 build](qt5-lts.md), also add the following lines.
Other dependencies can still pull in Qt6.

```text title="/etc/portage/package.use/mantid"
=sci-physics/mantid-6.16.1.1-r4 qt5 -qt6
x11-libs/qscintilla qt5
dev-python/qtpy pyqt5
dev-qt/qtgui:5 egl
```

Preview the chosen release with `emerge`. On a fresh desktop profile,
Portage may report a cycle involving Pillow, HarfBuzz, GLib and Docutils.
If that happens, add `--cycle-break=y` to the preview and check the
temporary build and the final USE flags. In the tested plan Portage
rebuilt Pillow with TrueType enabled after the temporary build.

```bash title="root #"
emerge --pretend --verbose --deep --with-bdeps=y =sci-physics/mantid-7.0.0.1
```

For Qt5, substitute `=sci-physics/mantid-6.16.1.1-r4` in the command.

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
