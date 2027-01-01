# Sealed & Blessed

Assigns, casts and tracks paladin auras, seals and blessings in WoW Forever.

![The board with one paladin's aura, seal and blessings per class](curseforge/gallery/board-ingame.png)

## Features

- **Assigned seals:** give each paladin a judgement to keep on the boss: Wisdom, Light, Crusader or Justice. One click on your bar casts the seal.
- **Split blessings by spec:** keeps track of both Greater and single blessings, e.g. when you have one paladin and a class with different specs and needs.
- **Tracking per player:** a class only turns green when everyone in it has the blessing they should get from you. Hover to see who is missing what.
- **Aura colours:** green means your assigned aura is on. Yellow means you switched to a resistance aura (Shadow, Frost or Fire), so you can swap for one fight without being reassigned. Red means no aura, or the wrong main aura (Devotion, Retribution or Concentration).
- **Auto-assign:** one click fills in every paladin. You can sort the preferred auras, seals and blessings for each spec.
- **Campfire buffs:** Auto-assign gives players the blessings they don't already have from a campfire first. **Due to recent changes** to the game, you can't see which campfire buffs other players have, so it assumes that they have the same ones as you. Sit at the same fire as your group. You can turn it off.
- **Next button:** keep clicking it to cast whatever is needed most, in the right order. You can bind it to a key, which also works with the bar hidden.
- **Report:** writes the assignments to group chat. You choose whether it includes auras, seals and blessings.

## Matches your UI

**Works with ElvUI and EllesmereUI** textures and fonts, or any others shared through LibSharedMedia. The bar can be horizontal or vertical, and you can change its size, spacing, colours, border and opacity, or hide the parts you don't use.

## How to use it

Type `/sb` or click the minimap button to open the board. On the casting bar, left-click a class for the Greater Blessing and right-click for the next single one.

The leader and raid assistants can change everyone's assignments. Everyone else can change only their own, unless a paladin turns on **Free Assignment**.

## Notes

- Blessings and auras sync both ways with PallyPower. Seals are only visible to players with Sealed & Blessed, but **Report** writes them to group chat.
- The seal on the boss isn't tracked. Keeping it up is up to the paladin.
- Created by AI (Claude).

Found a bug or have an idea? Open an issue on [GitHub](https://github.com/agaulitz/SealedAndBlessed/issues).

The [manual](MANUAL.md) explains everything in detail: the board, how Auto-assign chooses, the casting bar and the limits set by the game.

## Install

1. Download the `SealedAndBlessed` zip (not "Source code") from the [latest release](https://github.com/agaulitz/SealedAndBlessed/releases/latest).
2. Extract it into `World of Warcraft\_forever_\Interface\AddOns`.
3. Type `/reload` in the game, or restart it if the addon doesn't show up.

## Tests

`luajit tests/run.lua` from this folder. `luajit tests/preview.lua out.html` draws the windows without the game.

## Libraries

LibStub, CallbackHandler, ChatThrottleLib, LibSharedMedia and [LibPallyPowerSync](https://github.com/Langmans/LibPallyPowerSync-1.0) (MIT). No code or textures from PallyPower.

## Licence

[MIT](LICENSE). The libraries in `Libs` keep their own licences.
