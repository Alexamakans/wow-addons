# TrainerPlan

A World of Warcraft: Forever addon (interface 16001) that shows what your class trainer teaches at each level.

- Open your class trainer once. The addon saves everything it teaches, including spells you're too low level for and spells you already know. The trainer's filters are switched on for the read and put back afterwards.
- The data is account-wide and keyed on class, so every character of that class can use it after one visit by any of them.
- Each spell remembers which races the trainer taught it to, so once a race has visited it sees exactly what it's taught, and spells only some races learn (such as priest racials) only show for those races. A race that hasn't visited yet sees the spells every visiting race was taught; its own racial spells appear after its first visit. While only one race has visited, there's nothing to compare with, so that race's racial spells also show for other races until they visit (`/trainer` notes this).
- Every visit keeps the data current: changed levels and costs are updated, new spells are added, and spells the trainer no longer teaches your race are removed (a spell is deleted once no race is taught it). Game updates are picked up the next time you visit, without losing other races' spells.
- `/trainer` lists what you can train right now and what comes at the next levels, with the cost. Spells you already know are left out.
- `/trainer show` opens a trainer window anywhere: every spell with its icon, rank, required level (red while you're too low) and cost, with the trainer's Available / Unavailable / Known filters. Hover a spell for its tooltip. Click spells to select them; the bottom right adds up how many you selected and what they cost (known spells cost nothing), and **Clear** deselects them. The selection lasts for the session. The bottom left shows what you can train right now and what it costs. Drag to move, Esc to close.
- A **"Train now" panel** on screen lists the spells you can train right now, each with its cost, and the total (red when you can't afford all of it). Hover a spell for its tooltip. Below that, **Next at level N** lists the spells coming at the next level that has any, dimmed, with their own total. When both sections show, their totals become subtotals and a combined **Total** goes underneath; turn that part off with the **Show what's next in the panel** option or `/trainer panel next`. The panel hides when there's nothing to train now or next, and lets clicks through. Move it in **Edit Mode** (Esc → Edit Mode): it gets the Edit Mode highlight there and can be dragged, even when empty. The position is saved per account. The **Panel pin point** option (top left, top middle, top right, middle left, middle, middle right, bottom left, bottom middle or bottom right; top right by default) picks the point of the panel that stays put while the list grows and shrinks. Changing it doesn't move the panel.
- On level up, a chat message lists what's new at the trainer.

Weapon masters and profession trainers are ignored. A trainer counts as your class trainer if it teaches spells with ranks ("Rank 2"); weapon masters' skills have none. Data that older versions saved from a weapon master is removed when the addon loads.

Whether you know a spell is checked by its spell ID, which comes from the trainer's tooltip. Learning a higher rank replaces the lower ranks in your spellbook, so a rank also counts as known when you know a higher rank of the same spell. If a spell ID can't be read, the spell still shows by level but is left out of "Train now".

The trainer doesn't say what level a spell needs once you know it. A visit keeps the level an earlier visit saw. If every visitor so far already knew a spell, its level is unknown: it's listed under "Level unknown" and left out of "Train now" until a character who doesn't know it visits.

## Install

Link or copy the `TrainerPlan` folder into `_forever_/Interface/AddOns/` and restart the client.

## Options

Esc → Options → AddOns → **TrainerPlan**, or `/trainer options`.

## Commands

| Command | Effect |
|---|---|
| `/trainer` (`/trainerplan`) | What you can train now and at the next levels |
| `/trainer show` | Open/close the trainer window |
| `/trainer 20` | What the trainer teaches at level 20 |
| `/trainer 20-30` | Every level from 20 to 30 |
| `/trainer all` | Every level |
| `/trainer announce` | Toggle the level-up message |
| `/trainer panel` | Toggle the "Train now" panel |
| `/trainer panel reset` | Move the panel back to where it started |
| `/trainer panel next` | Toggle the next level's spells in the panel |
| `/trainer forget` | Delete the saved data for your class |

## Tests

```sh
luajit tests/run.lua   # scanning and planning against a simulated trainer
```
