# Prompt: Card Index popup (collection, tier tabs, per-card set rewards)

Copy everything below the line into your AI session (Claude Code, Cursor…) opened at
`C:\Users\ryanu\Documents\anime-card-game`.

---

## Task

Rebuild the **Index** (opened by the right-rail Index tile) as its own popup that looks and works
like the reference clip `C:\Users\ryanu\Videos\Desktop\card-game-inspo\index_vid.mp4`:
- A blue **INDEX** header with the total collected count.
- A **detail panel** on the left for the selected card.
- **Tier tabs** with counts.
- A 5-column **portrait grid** where uncollected cards are dark with a padlock and collected
  cards show their portrait and a progress count.
- Collecting a card enough times completes it and pays a **set reward**.

Before you start:
1. Read `CLAUDE.md` and `game.md` (the Lobby, "Look & feel", "Colours" including tier colours,
   "Text", "Buttons", "Motion"). They take priority over this prompt. Match the reference's
   **layout, structure, behaviour and timing**, but use our own cards, tiers, wording and art.
   - **Base stats stay on the server** (`game.md`): the index shows portraits, names, series,
     tiers and the player's own progress, never stats.
2. Use the **Roblox Studio MCP**: call `list_roblox_skills` and `get_best_practices` first, and
   check current docs (`http_get`) for any API you use.
3. Use the **Blender MCP** (Blender open, addon connected) for the new art: the animated tier
   frames for the detail panel (see "Art"), a padlock icon, and a cash icon if the existing one
   doesn't fit. Follow the `assets/ui/` pipeline: render to transparent PNGs, pack into a sheet,
   upload, set the asset id in the module that owns the sheet, and commit the `.blend` and `.py`.
4. You can't play the .mp4 directly. Frames are already extracted to
   `C:\Users\ryanu\Videos\Desktop\card-game-inspo\index_vid_frames\`: `overview_00…07.jpg` (one
   frame every 0.5 s, timestamped) and `every_0.5s\` (single frames). Study them first.
5. Don't playtest, screenshot or record the game to check your work: I'll test it in Studio
   myself.

## What exists today (read these first)

- `src/server/Services/LobbyWorldService.luau` (`LobbyWorld.Init`): builds
  `ReplicatedStorage.PublicCardIndex`, one `StringValue` per card (Name = card id, Value = name)
  with the attributes `Series`, `Portrait`, `Tier` (S/A/B/C from `Cards.GetTier`) and
  `RectX/RectY/RectSize`. There are 143 cards in 22 series (`src/server/Data/Characters.json`).
- `src/client/Controllers/LobbyController.luau`:
  - `showCatalog()` currently draws the index as series sections of cards (`LobbyCards.Series`)
    in the shared `LobbyPanel`.
  - The Index tile is `indexTile` (`pickIndexCard` shows a fixed S-tier face).
  - `openPage()` already routes the Shop/Skins/Rewards/Titles popups and closes the others.
- `src/client/UI/CardView.luau`: draws a card portrait from `image` + `imageRect`, with tier
  frame colours. Reuse it for portraits.
- `src/client/UI/PopupKit.luau` + `ShopView.luau` / `SkinsView.luau`: the shared popup pieces
  and patterns (fixed header, scrolling body, fit-to-screen `UIScale`, open pop, instant close,
  `chunky` buttons, tabs `TAB_ON` / `TAB_OFF`). **Build the popup from these**, so it matches
  the other popups.
- `src/server/Services/ProgressionService.luau`: the profile, saving, the client snapshot and
  `Progression.RecordMatch(player, won, bought, mode)`.
- `src/server/Services/MatchService.luau`: it calls `RecordMatch(player, won,
  #auction.won[player], match.mode)`, so it knows **which cards** each player won in the auction.
- **Nothing tracks per-player card collection yet.** That's new (see "Collection rules").

## What the reference shows (index_vid.mp4, 34 s)

| Time | What happens |
|---|---|
| 1.0 → 1.5 s | Index tile clicked: the popup pops in, full size by ~1.5 s with a slight overshoot. **ALL** is selected, and the detail panel shows the first card. |
| 3.0 → 3.5 s | Click the **COMMON** tab: the tab turns gold, the grid shows only that tier from the top, and the **first card of the tab is selected** (detail panel updates). |
| 4.5–8.0 s | RARE → LEGENDARY → MYTHICAL tabs: same behaviour. The detail panel's portrait frame changes with the tier: plain white for common, light blue glow for rare, **animated orange flames** for legendary, **animated purple energy with lightning flickers** for mythical. |
| 8.5–13.5 s | Mouse-wheel scroll through the grid (scroll bar on the right, no bounce). **Hovering a tile gives it a yellow outline**, and **clicking a tile selects it**: yellow outline, and the detail panel swaps to that card. |
| 9.5–10.0 s | The detail panel's last line **alternates** every ~2–3 s between "FOUND IN <SERIES> MODE!" and "USE IN A MATCH TO COLLECT!". For a card with progress it reads "19 MORE TO GO!". |
| 13.5 s | A card with progress: the bar under the reward reads **"1/20 COLLECTED"** with a small yellow fill. |
| 33.0 → 33.5 s | Hover the X (it tilts), click: the popup is **gone on the next frame**. |

## Layout (design size, scaled to fit like `ShopView`)

- **Popup**: wide, ~75 % of screen width on desktop and ~95 % on phones, thick black/navy
  outline.
- **Header**: a **royal blue** gradient with the faint stud texture (`PopupKit.tiles`).
  - Left: big white **INDEX** in FredokaOne with a navy stroke.
  - Right: the total **collected / total** (e.g. "12/143") in big **gold** outlined text, then
    the red square **X**.
- **Body**: translucent dark grey (the lobby shows through slightly). Two columns:
  - **Left: detail panel** (~25 % width), a blue-grey inset panel with a navy outline, holding:
    - The **portrait** of the selected card in a square tier frame (see "Art"). Its name is in
      white outlined text at the bottom of the portrait, with the series (small) and tier name
      (small, in the tier colour) under it.
    - **SET REWARD** (small white caps), then the reward on one line: cash icon + green amount
      (e.g. "$1,000"), and optionally a second reward.
    - A dark **progress bar** with white text "N/T COLLECTED". The fill is yellow and grows with
      N/T. A completed card shows "COMPLETE!" in green.
    - A small white hint line under it, cycling every ~2.5 s (see "Behaviour").
  - **Right: tabs + grid.**
    - **Tier tabs** across the top: **ALL**, then one per tier from lowest to highest (C, B, A,
      S). Each is a small dark button with the tab name in its tier colour and "collected/total"
      under it. The selected tab is **gold** with dark text.
      - Name the tiers with words or letters: ask me (e.g. COMMON / RARE / EPIC / LEGENDARY, or
        C / B / A / S).
    - **Grid**: 5 columns of portrait tiles (4 on phones), small gaps, a thin scroll bar on the
      right, no bounce. Each tile is a portrait-ratio square with:
      - The **tier-coloured border**.
      - The **series emblem** small at the top-left, reusing the universe badge art from the
        universe vote if it exists, otherwise skip it.
      - The **name** at the bottom on a dark strip. Long names shrink or wrap to two lines.
      - A **progress count** "N/T" at the top-right when N > 0.
      - **Uncollected (N = 0)**: the portrait is darkened and desaturated, with a big **orange
        padlock** in the middle. The name is still shown, as in the reference.
      - **Collected (N ≥ 1)**: the portrait is in full colour. **Complete (N ≥ T)**: a small green
        check badge and a soft tier-coloured glow.
- **Order**: within a tab, sort by series, then by name (stable). ALL sorts by tier from highest
  to lowest, then series, then name. Ask me if you'd rather sort collected cards first.

## Collection rules (new; server-authoritative, saved)

- A card is **collected** each time the player **wins it in an auction** (the cards in
  `auction.won[player]`), counting completed matches only. Practice matches don't count, the same
  as they pay nothing. Ask me if bot/practice matches should count.
- Save `p.cards = { [cardId] = count }` in the profile. Give it a default `{}` for old profiles,
  never overwrite good data after a failed load, and cap each count at its target T. **The PR must
  say it touches saving.**
- Change `RecordMatch` (or add `Progression.RecordCards(player, cardIds)`) so `MatchService`
  passes the **ids** of the cards won, not just how many. Validate the ids against the card list.
- **Targets and rewards per tier** go in `src/shared/LobbyCatalog.luau` /
  `Config.luau` (e.g. C: T 10, $500 · B: T 15, $1,000 · A: T 20, $5,000 · S: T 20, $10,000).
  Propose numbers that fit our economy and ask me before you finalise them.
- When a card reaches T, the server pays its set reward **once** (store
  `p.cardRewards[cardId] = true`) and sends a toast ("Set complete: <name>! +$5,000").
  - The reference doesn't show a claim button, so pay it automatically. Ask me if you'd prefer a
    CLAIM button on the detail panel.
- Send the player's `cards` counts to the client in the existing snapshot/update. The client
  never changes counts itself.

## Behaviour

- **Open**: the ALL tab, the grid at the top, the first card selected. Opening from the Index tile
  remembers nothing (ask me if it should remember the last tab).
- **Tab click**: the tab turns gold, the grid rebuilds for that tier from the top, and the first
  card is selected.
- **Tile hover**: a yellow outline (no scale). **Tile click**: select it (the outline stays
  yellow), and the detail panel swaps to it with a quick pop (scale 0.95 → 1, ~0.12 s) and its
  tier frame.
- **Hint line** under the progress bar cycles every ~2.5 s between:
  - "FOUND IN <SERIES> UNIVERSE!" (our word for the reference's "mode"),
  - "WIN IT IN AN AUCTION TO COLLECT!", and
  - when 0 < N < T, "<T−N> MORE TO GO!".
  - A complete card shows "SET COMPLETE!".
- **Live updates**: if the profile updates while the popup is open (after a match), update counts,
  locks, bars and the header total **in place** without resetting the tab, selection or scroll. A
  card that just became collected or complete gets a short pop + sparkle (off with
  ReduceArenaEffects).
- **Performance**: build tiles once per open (143 cards), reuse them on tab switches (show/hide
  and re-order rather than destroy and recreate), and load portraits from the existing image +
  `imageRect`. Animated frames only run on the detail panel, never on grid tiles.
- **Badge**: the Index tile badge shows sets completed since the player last opened the Index.
  Ask me if you'd rather have no badge.

## Art (Blender MCP)

- **Detail-panel tier frames**, one per tier, rendered as transparent PNGs:
  - C: a clean white frame.
  - B: a light blue glowing frame.
  - A: purple energy with lightning flickers (a short flipbook, ~8–12 frames).
  - S: gold/orange flames (a flipbook, ~8–12 frames).

  Play the flipbooks on the client by stepping `ImageRectOffset` through a sheet at ~12 fps.
  Stop on a static frame with ReduceArenaEffects. Keep these our own tier colours (S gold,
  A purple, B blue, C grey/white). The reference's colours are only a guide.
- A glossy **orange padlock** icon for locked tiles, and a small **green check** badge for
  complete cards.
- Reuse the existing cash icon (`OfferSlot` cash cell / `ShopArt`) for the set reward.

## Motion (measured; ReduceArenaEffects turns it all off)

- **Open**: a pop ~0.6 → 1, Back ease, ~0.2–0.3 s (as in `ShopView`).
- **Close** (X, Escape / gamepad B, or opening another page): instant.
- **X and tabs**: hover grows ~8 % and tilts ~-4° in ~0.1 s, stays tilted while hovered, and
  returns in ~0.1 s; press squash ~0.92 (`PopupKit.chunky`). Tabs grow without tilting.
- **Tiles**: hover adds an outline only. Selecting one pops the detail panel (above).
- **Tier frames**: loop continuously while visible.

## Done when

- [ ] The Index tile opens the INDEX popup, and only one popup is open at a time. The old
      `showCatalog()` series list in `LobbyController` is removed, with no dead code left behind.
- [ ] Tabs, grid, selection, detail panel, cycling hint, header total and per-tab counts all match
      the rules above. Long names never overflow.
- [ ] Collection counts and set rewards are decided and saved on the server (ids validated,
      counts capped, each reward paid once, new fields defaulted). The PR says it touches saving.
      Stats never reach the client.
- [ ] Open/close/hover timings match the numbers above, and ReduceArenaEffects turns them off,
      including the frame flipbooks.
- [ ] The layout scales for desktop and small landscape phones (4 grid columns on phones), and
      touch targets are at least 44 px. Don't playtest or screenshot it yourself: I'll test it in
      Studio.
- [ ] `selene src` and `stylua --check src` pass. `game.md` describes the new Index and the
      collection rules.
- [ ] Before you start, ask me:
      1. The tier tab names.
      2. The targets and set rewards per tier.
      3. Whether practice/bot matches count.
      4. Auto-pay or a CLAIM button.
      5. Whether collected cards sort first.
      6. Whether to remember the last tab.
      7. What the Index tile badge should show.
