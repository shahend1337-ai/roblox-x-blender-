# Game design playbook (Roblox)

Contents: 1 Intake questions · 2 Core loop · 3 Genre templates · 4 Session design and retention · 5 Scope control · 6 One-page GDD · 7 Milestones · 8 Onboarding

## 1. Intake (ask at most 3 things, assume the rest)

If the user is vague ("сделай игру"), don't interrogate. State assumptions in one block and build. If you must ask, ask only: **genre/fantasy**, **solo or co-op**, **who plays it (age/platform)**. Everything else you decide and write down.

## 2. Core loop

Every Roblox game that retains has a 30–90 second loop with a visible reward:

`Do the thing → get currency/progress → spend on a stronger thing → the thing is now different/easier/more exciting`

Test the loop in grey boxes before any art. If the loop isn't fun with cubes, art won't fix it.

## 3. Genre templates

| Genre | Loop | Must-have systems | Typical pitfalls |
|---|---|---|---|
| Obby | Jump → checkpoint → harder stage | checkpoints, kill bricks, skip product, timer/leaderboard | stage 1 too hard; lag from moving parts |
| Tycoon | Collect → buy → income scales | plot claim, buttons, droppers/income, rebirth | per-part physics lag; data bloat |
| Simulator | Click/collect → sell → upgrade → zones | pets/tools, zone gating, eggs, leaderboard | grind without variety; pay-to-win pushback |
| Horror/monster | Explore → hide/solve → escape | monster AI, sound, lighting, objectives, jumpscare direction | too dark on mobile; unfair deaths; monster always cheats |
| Tower defense | Place → survive wave → earn → upgrade | pathing, targeting, wave director, placement validation | unbounded entity counts; balance |
| RPG | Quest → fight → loot → level | combat, inventory, quests, saves | scope explosion; economy inflation |
| Fighting/PvP | Match → fight → rank | hit detection, lag comp, matchmaking | exploits; unfairness at high ping |
| Roleplay/social | Hang out → customize → events | housing/avatars, chat, jobs | moderation, empty servers |

## 4. Session design and retention

- **First 60 seconds**: player acts within 5 s, gets first reward within 30 s, understands the goal within 60 s. No walls of text.
- **Session shape**: 10–25 minutes typical; give natural stopping points with a reason to return (timer, daily reward, unfinished unlock).
- **D1/D7 hooks**: daily rewards (small), streaks, collection goals, time-gated unlocks, social invites (rewarded), events.
- **Social**: co-op bonuses, shared goals; friends join friends — support `TeleportService` reserved servers/friend join.
- **Feedback**: sound + number pop + screen effect on every reward.

## 5. Scope control

- Vertical slice first: one map zone, one enemy, one currency, one upgrade tree branch, save/load. Playable end to end.
- A feature is only added if it feeds the core loop. Everything else goes to a "later" list.
- Asset budget: reuse a trim sheet/atlas; 10 good props > 100 poor ones.
- Time-box: if a system takes more than a milestone, cut scope or simplify design.

## 6. One-page GDD template

```
Title / Pitch (1 sentence)
Target players & platforms
Core loop (arrows)
Progression (currency, upgrades, gating)
Systems list (each: owner module, remotes, data keys)
Content list (maps, enemies, items) with counts
Art direction (3 adjectives, palette, 2 references)
Audio direction
Monetization (passes, products) and what never gets sold
Risks and unknowns
Milestones M1..M4 with exit criteria
```

## 7. Milestones

- **M0 Prototype (greybox)**: movement, core loop, 1 enemy/obstacle, no data. Exit: someone else finds it fun for 5 minutes.
- **M1 Vertical slice**: real art for one zone, saving, UI, audio, mobile controls. Exit: 15 minutes of content, 0 blocking bugs.
- **M2 Content + economy**: breadth, balancing, tutorial, shop. Exit: new-player-to-end-of-zone-2 run.
- **M3 Polish + live-ready**: performance, analytics, ratings, thumbnails, release checklist.
- **M4+ Live ops**: updates and events.

## 8. Onboarding

- Teach by doing: a safe room where the first action is the core verb. Tooltips only at the moment needed (ProximityPrompt text, contextual hint).
- Controls shown per device (keyboard glyphs vs touch buttons).
- Never block progression on a long cutscene; allow skip.
- Horror: establish rules early (what hurts you, how to hide), make the first scare fair, then escalate.
