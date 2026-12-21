# Changelog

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
