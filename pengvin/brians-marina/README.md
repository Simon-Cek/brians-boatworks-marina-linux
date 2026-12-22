# Brian's Boatworks & Marina (Linux) — PengVIn package

This is the PengVIn (Ubuntu/Linux) side of the marina remake. The mod's gameplay script is
`../../scripts/brians_marina.luau` (top-level `scripts/` of this repo); this package only adds
the small native bridge that tells [VISE](https://github.com/letilav0/VISE) where the script
folder is, so VISE stages the script and runs it in the title. There is no native plugin code —
the same bridge-only shape as the Jason's House and palmshift mods.

Milestone status and the full plan: [`../../PLAN.md`](../../PLAN.md).

## Install

Copy this folder's `mod.toml`, `libbrians_marina.so` and the repo's `scripts/` into PengVIn's
mods folder:

```sh
mkdir -p ~/.local/share/PengVIn/mods/brians-marina
cp mod.toml libbrians_marina.so ~/.local/share/PengVIn/mods/brians-marina/
cp -r <repo>/scripts ~/.local/share/PengVIn/mods/brians-marina/
```

Make sure `vise` is installed and enabled (`~/.local/share/PengVIn/mods/.pengvin/state.toml`
contains `vise = true`), and that `brians-marina = true` is set there (or rely on this package's
`mod.toml` `enabled = true`). Start the game: VISE logs
`staged Luau scripts from .../brians-marina/scripts`, and the script's own
`brians-marina: v0.1.0-m1 loaded ...` line follows.

The script needs `game_ui.luau` in VISE's `scripts/lib` folder for the map icon and menu
(VISE ships it); without it the script logs that and stays quiet.

## Build from source

The package follows the mod-browser layout: it expects `sdk/pengvin-mod` and `vise-bridge` to be
next to it (as in a PengVIn `mod-browser/source` checkout) and builds with the pinned toolchain
(1.100.x, see that tree's `rust-toolchain.toml`):

```sh
cargo build --profile quick   # produces target/quick/libbrians_marina.so
```

Standalone (outside a source tree), point the two path dependencies at your copies of
`pengvin-mod` and `vise-bridge` instead (absolute paths work), then copy `mod.toml`, the `.so`
and `scripts/` into `~/.local/share/PengVIn/mods/brians-marina/` as above.