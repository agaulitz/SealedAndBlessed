# Sealed & Blessed

Assigns and tracks paladin auras, seals and blessings in WoW Forever. It plans by talent spec instead of by class, and works together with players who use PallyPower, Benediction or anything else that speaks PallyPower's messages.

`/sb` or the minimap button opens the board.

It can be on at the same time as PallyPower, which is handy for comparing them, but use one of them in a real raid. Both send assignments in your name and neither listens to the other on the same computer, so other players see whichever spoke last.

## The board

One row per paladin, and from left to right **aura, seal, blessings per class**. It shows who is assigned what. How the buffs stand is on the casting bar, and in the tooltips here.

- Click or scroll a cell to change it, right-click to go back.
- `+2` on a cell means two players of that class get a single blessing from this paladin instead.
- Click a class icon to see its players, their specs, and every paladin's blessing on them. Click there to give one player a single blessing.
- Right-click a paladin's name to set their spec by hand or leave them out of auto-assign.

**Seal** is the judgement that paladin keeps on the boss. Only players with Sealed & Blessed see it; use **Report** to tell the others in chat.

| Button | Does |
|---|---|
| Auto-assign | Auras, seals and blessings for everyone. The small arrow does just one of them. |
| Free Assignment | Lets anyone in the group with the addon change *your* row. |
| Clear | Empties every row you may change. |
| Report | Writes the assignments to group chat. Choose auras, seals and blessings under Settings, General. |

The leader and raid assistants can change everyone. Everyone can change themselves. The same is checked for changes that come in from others.

## Auto-assign

With N paladins, everyone gets the first N blessings on their spec's list. Greater Blessings are picked so that the fewest players need a single one. Four druids, two paladins: one gives Greater Kings, the other Greater Might and a single Wisdom to each restoration druid.

The defaults:

| Spec | Blessings, best first |
|---|---|
| Arms and Fury warrior, rogue | Might, Kings |
| Retribution paladin | Might, Kings, Wisdom |
| Protection warrior | Kings, Might |
| Protection paladin, Feral druid, Survival hunter, Enhancement shaman | Kings, Might, Wisdom |
| Beast Mastery and Marksmanship hunter | Kings, Wisdom, Might |
| Mage, warlock, Shadow priest, Balance druid, Elemental shaman | Kings, Wisdom |
| All healers | Wisdom, Kings |

| Paladin | Aura | Seal |
|---|---|---|
| Holy | Concentration, Devotion, Retribution | Wisdom, Light |
| Protection | Devotion, Retribution, Concentration | Wisdom, Light |
| Retribution | Retribution, Devotion, Concentration | Crusader, Wisdom, Light |

The blessings were compared in December 2026 with the [WoWSims Forever](https://wowsims.com/forever) simulator, its stat weights and character stats from raid logs. At level 60 Might is 133 melee attack power, Wisdom 40 mana per 5 seconds and Kings 10% of all stats. Might does nothing for ranged attacks or spells. Close calls: Retribution (Might or Kings), and Frost mage, warlock and Elemental shaman (Kings or Wisdom). For healers it is mana that was compared: over three minutes Wisdom gives 1.4 to 3 times what Kings does.

An aura is given once per party, a resistance aura and a seal once per raid. All lists can be sorted per spec under Settings, Auto-assign.

Specs come from, in this order: what you set by hand, the player's own addon (Sealed & Blessed, or BigWigs and others with LibSpecialization), and inspecting their talents. Inspecting needs them nearby and you out of combat. Until a spec is known, the class's own list is used.

## The casting bar

For paladins. **Aura, seal, classes, next**, side by side or stacked (Settings, Bar).

- **Class:** left-click casts the Greater Blessing, right-click the next single one that is due. Hover for the players; click one to bless only them. The button shows only the status colour; the time left is in the list you get on hover.
- **Next:** whatever is most useful now. A class gets its Greater Blessing, even for one player if you have the legacy talent Reagent Economy (no symbols needed) or Permanence (lasts longer). Without them, a lone player who needs one gets a single blessing, which saves a Symbol of Kings. Sealed & Blessed notices both talents from your own casts. Otherwise single blessings are only for players whose spec needs something else than the rest of their class, and come after it, because casting a Greater Blessing removes your own singles from that class. Give it a key under Settings, Bar; the key also works while the bar is hidden. During a fight it keeps the spell and target it had at the start. If you have no symbols, it uses single blessings, unless the Reagent Economy legacy talent makes Greater Blessings free.
- **Aura:** green with your assigned aura on, yellow with a resistance aura on instead, red with none or another one. So you can switch to a resistance aura for one fight without being reassigned.
- For blessings, red is missing, yellow is running out, green is fine. `~` means the time is an estimate. The seal is always green: judging uses it up, so its colour would say nothing.

## Textures and fonts

Under Settings, General you can pick any bar texture and font your other addons share through LibSharedMedia, such as those from ElvUI. The bar textures of EllesmereUI are listed too, as "Ellesmere: ...". If the addon a texture comes from is turned off, Sealed & Blessed uses its own.

### Campfire buffs

A Lodestone gives a weaker Might, a Mana Well a weaker Wisdom and a Fish Bowl a weaker Kings, and none of them stacks with the blessing. So Auto-assign first gives a player the blessings on their list that the campfire doesn't cover. A holy paladin with Wisdom from the campfire gets Kings; with both, Wisdom.

**Due to recent changes to the game (December 2026), you can't see which campfire buffs other players have.** You can only see that they have one and how long it lasts; its tooltip lists your own on everyone. So Auto-assign assumes that everyone with a campfire buff has the same ones as you. Sit at the same fire as your group. If someone sat at another fire, the assumption can be wrong and they may get a less useful blessing. Without a campfire buff of your own, nobody's counts. A buff counts with 30 minutes or more left. It is looked at only when you click Auto-assign. Switch it off with **Count campfire buffs** under Settings, Auto-assign.

## Limits set by the game

- Buttons can't change their target or spell during combat. They update when it ends.
- The game may hide buffs from addons in combat. The last known times keep running and are marked `~`.
- Addon messages can be blocked during boss fights. They are sent afterwards.

## Commands

`/sb` with `auto`, `bar`, `lock`, `settings`, `report` or `probe`. `probe` prints what works on your client, for bug reports.

## Tests

`luajit tests/run.lua` from this folder. `luajit tests/preview.lua out.html` draws the windows without the game.

## Libraries

LibStub, CallbackHandler, ChatThrottleLib, LibSharedMedia and [LibPallyPowerSync](https://github.com/Langmans/LibPallyPowerSync-1.0) (MIT). No code or textures from PallyPower.

## Licence

[MIT](LICENSE). The libraries in `Libs` keep their own licences.
