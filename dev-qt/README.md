# dev-qt — Qt5 LTS mirror

`::gentoo` removed its `dev-qt:5` packages in 2026 (bug
[#948836](https://bugs.gentoo.org/948836)). This category keeps the slot 5
split-module set alive at **5.15.19-lts-lgpl**, without QtWebEngine, with the
[KDE Qt5 Patch Collection](https://invent.kde.org/qt/qt) applied through the
overlay's `qt5-build.eclass`. That is newer than `::gentoo`'s final 5.15.18.

Qt6 is the default for `games-roguelike/dwarftherapist`,
`dev-embedded/qflipper`, `sci-physics/mantid` 6.16.1.1 and
`sci-physics/prismatic`. Use `qt5 -qt6` to select Qt5. qFlipper needs
`dev-qt/qtserialport` on this path. Mantid also needs the overlay's
Qt5-compatible `x11-libs/qscintilla` and `dev-python/qtpy[pyqt5]`.
The GUI in `dev-python/fabio` 2024.9.0 uses `dev-python/pyqt5`.

Upgrade Qt5 modules together to keep their private QtCore interfaces in
sync. If an application outside Portage needs a module such as
[`dev-qt/qtxmlpatterns`](https://github.com/istitov/stuff/issues/317),
select the module explicitly so Portage knows to keep it installed.

The [Qt5 LTS guide](https://istitov.github.io/stuff/guides/qt5-lts/) covers
installing a Qt5 consumer and checking what still depends on Qt5.

## Qt6

The overlay also carries `dev-qt/qtdatavis3d` for `dev-python/pyside[datavis]`.
The Shape2SAS calculator in `sci-physics/sasview` imports
`PySide6.QtDataVisualization`. Keep this module in sync with PySide and Qt6
until the calculator migrates to QtGraphs or drops the import.
