# Changelog

## 1.1.0-beta.1 (2026-12-30)

Beta: Master loot mode has not been tried in a raid yet. Please report anything
odd on GitHub.

- Make room: frees a few slots (5, adjustable) by merging just enough split
  stacks, and keeps them free until you click Fill. On the quick bar, in the
  window, as `/fill room` and as a key binding.
- Master loot mode (off by default): when you are the master looter and a boss
  dies, MayFill makes room as soon as combat ends, and fills your bags again
  20 seconds after you close the loot window.
- The quick bar is wider, with the new Make room and Loot buttons.

## 1.0.1 (2026-12-22)

- Much less work in combat: bags are only read again when they change, and
  buff changes other than Weight of Duty are ignored.
- Does nothing on buff changes while Warplate of Burden isn't equipped.
- MayFill has its own icon in the addon list.
- Automatic refill now tries again by itself about 10 seconds after a refill
  that was interrupted.

## 1.0.0 (2026-12-21)

First release.

- Fills every empty bag slot by splitting stacks, so Warplate of Burden keeps
  its Weight of Duty buff. The quick bar shows "Waiting for buff" while the
  server takes its few seconds to apply it.
- A priority list of up to 8 items to split, plus an optional "any stackable
  item" fallback.
- Restack merges the split stacks back together.
- Quick bar with the Warplate icon (click to fill, Shift-click to restack,
  right-click for the window), buff state, free slots, and Restack and Auto
  buttons.
- Chat line when the buff drops, and an optional automatic refill out of
  combat.
- Marker on split-list items in Baganator.
- `/fill`, `/fill go`, `/fill restack`, `/fill stop`, `/fill auto`,
  `/fill reset`, `/fill status`, `/fill debug`, and key bindings for Fill and
  Restack.
