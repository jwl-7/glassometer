# Glassometer

Assetto Corsa CSP Lua app (LuaJIT): one round glass gauge. It can't run outside the game, so check behavior in game (CSP Lua Debug app).

## Files

- `Glassometer.lua`: car state, ticks, text, needle, settings. `script.glass` and `script.settings` are the two window functions named in `manifest.ini`.
- `Glass.lua`: blurs the game (`dynamic::screen`) and draws the disc, all arcs, the boxes, the lights and the shift glow in one shader. `Glassometer.lua` fills `Glass.values` each frame, then calls `Glass.draw`.
- `.github/images/`: README pictures. They were rendered with the shader over a screenshot, not captured in game.

## Things to know

- **Dial units:** every length is in units, with the edge of the disc at 175 (`Glass.RADIUS`), times `scale` for pixels. The radius, the dial angles (140, 260) and the positions of the boxes and lights are in both the shader and the Lua code: change both.
- **Shader values:** never add or remove keys of `values` at runtime, the shader would be compiled again. A shader that fails to compile stops the whole app until it is reloaded.
- **Shader not ready:** `Glass.draw` returns false while it compiles, and a plain dark disc is drawn instead.
- **`dynamic::screen`** needs Graphics Adjustment to be on in CSP. Without it the glass is only dark.
- **Missing data:** `absInAction` and `tractionControlInAction` need `car.physicsAvailable`, which is false in replays and for remote cars. `turboCount` has the same limit, so the boost gauge goes by the boost seen so far.
- **`_color`** in `Glassometer.lua` is shared to save allocations: use it before the next call that sets it.

## Conventions

- EmmyLua types on every function with parameters or return values. CSP's definitions are in `assettocorsa/extension/internal/lua-sdk/ac_apps/lib.lua`.
- `UPPER_CASE` constants, `_name` for file-level state and cached math functions.

## Release

1. Raise `VERSION` in `manifest.ini`.
2. Zip `Glassometer.lua`, `Glass.lua`, `manifest.ini`, `icon.png`, `orbitron.ttf` and `LICENSE` as `Glassometer_v<version>/apps/lua/Glassometer/`.
3. Tag the GitHub release `<version>`, without a `v`.
