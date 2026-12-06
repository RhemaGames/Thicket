# Working in this project

## Interfaces follow the Thicket UI standard

The full standard: [Thicket-mgr's docs/ui-standard.md](https://github.com/RhemaGames/Thicket-mgr/blob/main/docs/ui-standard.md).
In short:

- The interface lives in `.tscn` files: layout, text, tooltips, dialogs, Timers and signal connections
  (`_on_<node>_<signal>` handlers). Scripts don't build controls (`Button.new()`, `Label.new()`, containers, theme
  overrides) that a scene can hold.
- Code makes UI only for dynamic lists, and then instantiates a component: a `.tscn` + `.gd` (in this project, `elements/`),
  preloaded at the top, that fills itself (`load_*()` or `@export` setters) and reports by its own signals.
- Every screen and component is a `.tscn` with a same-named snake_case `.gd`; nodes the script uses have unique
  names (`%Name`).
- Tests instantiate the real scene and find nodes by unique name.
- `Backend/` holds logic with no interface. Screens and parts with controls go in `elements/` (or the scene that
  owns them, as `Backend/setup.tscn` for first-time setup).
- Check the screens with `xvfb-run tests/portrait.sh OUT`: it renders every setup step, the game list and This
  machine, portrait and landscape, and runs the checks.
