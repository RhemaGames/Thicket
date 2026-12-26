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

## Interfaces follow the Thicket design reference

How everything looks: [thicket-design-reference](https://github.com/RhemaGames/thicket-design-reference), its `STANDARDS.md`
(in this project at `addons/thicket_design/` once the shared theme is in). Read it before any change to an interface.

- Colours, sizes and spacing come from its light and dark themes, by `theme_type_variation`. No `theme_override_*`, no
  `add_theme_*_override()`, no colours in scenes or scripts. A style that's missing is added there first.
- Every pull request that changes an interface has its checklist (section 6) and before and after pictures, light and dark.
- Ask the owner, naming it, before removing any control.
- The moving background and the buttons that slide up from the bottom stay. Everything else follows the reference.
