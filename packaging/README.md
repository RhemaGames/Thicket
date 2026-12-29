# Packaging the app

One tarball and one Flatpak serve arcades and desktops, and a .deb serves desktops: the app asks which it is at its first start
(`Backend/app_mode.gd`). Thicket-OS, an arcade's own service and installs from before 0.4.5 are arcades without asking;
`-- --mode=desktop` or `-- --mode=arcade` says so for one start. In the Flatpak the Apps page stays off, as it can't
start programs outside it; in the .deb it works. The names keep `thicket-arcade-`, as the updates look for them.

`packaging/server.cfg` is the Thicket network a desktop connects to. `package.sh` writes it into the build only; the
repo's `thicket_config.dat` has no server, so tests never reach a real one. An arcade doesn't use it.

```sh
GODOT=/path/to/godot packaging/package.sh     # dist/thicket-arcade-<v>-linux-x86_64.tar.gz
packaging/flatpak/build.sh                    # build/flatpak/repo (signed) + dist/thicket-arcade-<v>.flatpak
packaging/deb/build.sh                        # dist/thicket-desktop_<v>-<r>_amd64.deb (PKG_RELEASE=r)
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

`deb/build.sh` builds `thicket-desktop` from the same tarball: in `/usr/lib/thicket-desktop`, started by
`thicket-desktop`, always as a desktop (`--mode=desktop`), so it never asks. It can be installed beside the Flatpak;
each has its own settings and games. `publish.sh --deb dist/thicket-desktop_<v>-1_amd64.deb` publishes it, and VM
scenario 52 installs, upgrades and removes it.
