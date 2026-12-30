# MayFill

**Fills every empty bag slot by splitting stacks, so Warplate of Burden keeps its Weight of Duty buff.**

Made for **WoW: Forever**.

> **Made with AI:** this addon was written with the help of an AI coding
> assistant (Claude). If something behaves oddly, please open an issue on
> GitHub.

## Why

**Warplate of Burden** only grants its buff, **Weight of Duty**, while your
bags are completely full. The server gives it a few seconds after the last
slot is filled. Filling them by hand means splitting stacks one by one, and every time
you sell or use something you have to do it again. MayFill does it in one click.

## What it does

- **Fill bags:** splits single items off the stacks you choose into every
  empty slot, one move at a time, until your bags are full.
- **Mix of items:** put up to 8 items in a priority list. MayFill uses the
  first one with stacks to spare, then moves on to the next. Optionally it
  then uses any other stackable item (never quest items).
- **Restack:** one click merges the split stacks back together, for when you
  need room to loot.
- **Make room:** merges just enough split stacks to free a few slots (5, you
  can change it) and keeps them free until you click Fill.
- **Master loot mode:** for master looters who assign items to themselves.
  Makes room after a boss kill and fills your bags again after you loot. See
  below.
- **Quick bar:** a small movable bar with the Warplate icon, the Weight of Duty state,
  free slots, and **Make room**, **Restack**, **Loot** and **Auto** buttons, so you rarely need the
  window. The icon pulses when you can refill. Click it to fill, Shift-click
  to restack, right-click for the window.
- **Buff lost:** a chat line when the buff drops and you can refill. Or switch
  on **Refill automatically** and MayFill fills again on its own (out of
  combat; it pauses after a Restack or Make room until you click Fill again).
- **Safe:** never runs in combat, waits for the server to confirm each move,
  and stops if anything unexpected lands on your cursor.

## Picking items

Open `/fill` and drag an item from your bags onto one of the slots, or click
**Add from bags...** and pick one from the list. Right-click a slot to remove
it, Shift-click to move it to the front. Works the same with Blizzard bags,
**Baganator** or any other bag addon.

With Baganator, items on your split list get a small blue marker in the top
left corner. You can move or switch it off in Baganator's settings
("Icon Corners", entry "MayFill: split list").

## Master loot mode

Off by default. Switch it on with the **Loot** button on the quick bar, in
`/fill`, or with `/fill loot`.

1. A boss dies and you are the master looter. As soon as you are out of
   combat, MayFill frees the number of slots you set.
2. The quick bar says **Ready to loot**. Open the corpse and assign the items,
   by hand or with your loot addon. MayFill never assigns anything itself.
3. 20 seconds after you close the loot window, your bags are filled again,
   also when Auto is off. Opening the corpse again restarts the wait. If you
   never open a loot window, they are filled after 3 minutes.

Wait for **Ready to loot** before you open the corpse: loot addons often
assign items the moment the window opens. For trash, chests or anything else,
use **Make room**. Weight of Duty drops while slots are free.

## Good to know

- Special bags (quiver, ammo pouch, soul bag) only take their own kind of
  item. Put arrows or bullets in the list to fill a quiver or ammo pouch.
  If your bags look full but the buff is missing, MayFill tells you which
  free slots it couldn't fill.
- Bag sorting (including Baganator's sort) merges stacks again and undoes
  the fill. Fill after sorting, not before.

## Commands

- `/fill` (or `/mayfill`) opens the window.
- `/fill go` fills your bags, `/fill restack` merges the stacks back,
  `/fill room` makes room, `/fill stop` stops any of them.
- `/fill loot` switches Master loot mode on or off.
- `/fill auto` switches automatic refill on or off, `/fill reset` moves the
  quick bar back to the middle of the screen.
- `/fill status` prints what MayFill sees (every container, and the
  Weight of Duty buff), `/fill debug` prints each move.
- Key bindings for **Fill bags**, **Restack** and **Make room** are in the game's
  Key Bindings menu under MayFill.
