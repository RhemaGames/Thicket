# Packaging the arcade app

```sh
GODOT=/path/to/godot packaging/package.sh     # dist/thicket-arcade-<v>-linux-x86_64.tar.gz
packaging/flatpak/build.sh                    # build/flatpak/repo (signed) + dist/thicket-arcade-<v>.flatpak
```

`package.sh` exports the "Linux" preset (`packaging/export_presets.cfg` when the project has no
`export_presets.cfg`, which isn't in git). The version is `config/version` in `project.godot`, released together
with Thicket-Service's. The tarball also carries `godot-runner`, the `GODOT` binary itself (same Godot version as
the project, checked): release exports refuse `--main-pack`, so the app runs `.pck` games with it.

`flatpak/build.sh` builds `com.rhemagames.Thicket` on the freedesktop 25.08 runtime in Flathub's builder image
(docker, privileged) and signs it with the archive key from Thicket-Service's `packaging/keygen.sh`
(`~/.config/thicket-packaging`; `NO_SIGN=1` for an unsigned look). Thicket-Service's `packaging/publish.sh
--arcade ... --flatpak build/flatpak/repo` publishes both; its `doc/packaging.md` has the details and the
Flatpak's known limits, and its VM scenario 35 installs and runs it.
