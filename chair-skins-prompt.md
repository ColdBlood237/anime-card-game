# Prompt: Chair Skins popup (the player's chair locker)

Copy everything below the line into your AI session (Claude Code, Cursor…) opened at
`C:\Users\ryanu\Documents\anime-card-game`.

---

## Task

Give the left-rail **Skins** tile its own popup, **CHAIR SKINS**: a locker that shows the
chairs the player **owns**, each slowly turning in 3D, with an **EQUIP** / **EQUIPPED** button.
Match the reference clip `C:\Users\ryanu\Videos\Desktop\card-game-inspo\skins_vid.mp4` and the
still I shared (a gold "CHAIR SKINS" header, a 3-column grid of chair cards, the last row
centred).

**This popup is not a shop.** It is the player's own collection: only the chairs they already
own, and the only action is equipping one. It has no prices, cash or Robux icons, buy
buttons, locked or out-of-stock chairs, stock timer, and no links or buttons to the Shop.

Before you start:
1. Read `CLAUDE.md` and `game.md` ("Look & feel", "Colours", "Text", "Buttons", "Motion", and
   the chair section). They take priority over this prompt. Match the reference's **layout,
   structure, behaviour and timing**, but use **our own** chairs, names and wording.
   - The reference shows a chair named after a real anime character with that character's face
     on it. **Never** use real anime names or likenesses. Use our original chairs from
     `LobbyCatalog.Skins` / `ChairModels` / `assets/ui/lobby-chairs.blend`.
2. Use the **Roblox Studio MCP**: call `list_roblox_skills` and `get_best_practices` first, and
   check current docs (`http_get`) for any API you use.
3. The chairs are live 3D (`ViewportFrame` + `ChairModels.Create`), so no new icons are needed.
   If you do want a new icon (for example a small chair icon in the header or the empty state),
   render it with the **Blender MCP** (Blender open, addon connected), following the
   `assets/ui/` pipeline: glossy 3D, navy outline, transparent PNG, packed into a sheet,
   uploaded, asset id set in the module that owns the sheet.
4. You can't play the .mp4 directly. Frames are already extracted to
   `C:\Users\ryanu\Videos\Desktop\card-game-inspo\skins_vid_frames\`: `sheet_00…03.jpg`
   (the whole 9 s clip every 0.1 s, timestamped), plus `every_0.1s\` and `every_0.5s\`
   (single frames). Study them first.
5. Don't playtest, screenshot or record the game to check your work: I'll test it in Studio
   myself.

## What exists today (read these first)

- `src/client/UI/PopupKit.luau`: the shared popup pieces (`chunky` button with hover
  grow/tilt and press squash, `tiles` header texture, `text`, `gradient`, `stroke`, `spin`,
  `reduced`, colours). **Build the new popup from these**, so it matches the Shop and Rewards
  popups.
- `src/client/UI/ShopView.luau`: the Shop popup. It contains the patterns to copy:
  - The fixed header + scrolling body.
  - The fit-to-screen `UIScale`.
  - The open pop (~0.6 → 1, Back, ~0.2 s) and instant close.
  - The CHAIR SKINS cards' `ViewportFrame` chair preview with its slow turn (stopped by
    ReduceArenaEffects), and the EQUIP / EQUIPPED states.
  - Move anything you need from it into `PopupKit` (or a small shared `ChairPreview` module)
    instead of copying it.
- `src/client/Controllers/LobbyController.luau`:
  - `openPage("Skins")` currently opens the **Shop** scrolled to CHAIR SKINS. Change it to open
    the new popup.
  - Keep `opened`, the Shop/Rewards close-each-other logic, the HUD hiding while a popup is open
    (`rewardsOpen`-style check), and `request:FireServer("Snapshot")` on open.
  - The **Skins tile badge** currently counts chairs in stock that the player can afford, which
    is shop logic. Ask me whether it should count newly owned chairs the player hasn't seen yet
    in this popup, or have no badge.
- `src/server/Services/ProgressionService.luau`: today `buy(profile, id)` also equips a skin
  the player owns. Add a separate **`"Equip"`** action for this popup that **only** equips
  (string id, the skin exists, the player owns it, cooldown respected) and can never spend
  cash, so EQUIP can't turn into a purchase. Leave the Shop's `"Buy"` as it is.
- `src/shared/LobbyCatalog.luau` (`Skins`: id, name, price, color), `src/shared/ChairModels.luau`.

## What the reference shows (skins_vid.mp4, 9 s)

| Time | What happens |
|---|---|
| 1.7 s | Tile clicked: an **"Unlocked: 4/82"** label flashes in first, big white outlined text. |
| 1.8 → 1.9 s | The popup **pops in** (from slightly small, with a quick fade) and is full size by 1.9 s. The "Unlocked: X/Y" label sits **under the popup**, centred. |
| 2.0–8.9 s | Idle: **every chair turns slowly and continuously** in its card (about one turn every ~6–8 s). |
| 3.1–3.7 s | Hover **EQUIP**: it grows ~8 % and tilts ~-5° in ~0.1 s, stays tilted while hovered, and returns in ~0.1 s. The card doesn't move. |
| 3.9–4.5 s, 4.6–5.2 s | Same hover on the other EQUIP buttons. |
| 5.7–6.2 s | Hover **EQUIPPED**: it also tilts and grows, but clicking does nothing. |
| — | The clip never shows an equip click or the close. Use the Shop's instant close (X, Escape / gamepad B, opening another page). |

## Layout (design size, scaled to fit like `ShopView`)

- **Popup**: roughly square-ish, ~55–60 % of screen width on desktop and ~95 % on phones, thick
  navy/black outline.
- **Header**: **gold → amber** gradient with the faint stud texture (`PopupKit.tiles`), big white
  **CHAIR SKINS** in FredokaOne with a navy stroke on the left, and the same square **X** as the
  Shop on the right (magenta/red, white X, pink inner border).
- **Body**: translucent dark grey (the lobby shows through clearly), and it scrolls vertically
  when there are more rows than fit (thin scroll bar on the right, no bounce).
- **Grid**: **3 columns** of square-ish cards with even gaps; an incomplete last row is
  **centred** (the reference's 4th chair sits alone in the middle). Order: the **equipped chair
  first**, or catalogue order with the equipped one highlighted (ask me which).
- **Card**:
  - A dark translucent fill with a thin black/navy outline and no rounded art frame.
  - The chair name at the top, centred, in **two lines** if needed, in gold/orange GothamBlack
    with a navy stroke (smaller than the header). Don't add "Chair" if the name already ends with it.
  - The 3D chair in the middle, slowly turning.
  - A wide **lime-green** button at the bottom: **EQUIP**, or **EQUIPPED** on the equipped
    chair. EQUIPPED stays green with a slightly darker fill and isn't clickable.
- **Counter** under the popup: **"Unlocked: X/Y"**, where X is the number of owned chairs and Y
  the size of `Catalog.Skins` (the free classic chair counts as owned). Use big white outlined
  text, centred, the same width as the popup.
- If the player owns only the free classic chair, the grid simply shows that one card,
  centred and EQUIPPED.

## Behaviour

- **EQUIP** sends the server request and shows a brief "…" on the button. Only when the
  server's update arrives does the button become EQUIPPED, the old one EQUIP again, and the
  equipped chair's card pops (scale 1.06 → 1, ~0.15 s). If the server says no, show its toast
  and restore the button.
- Owned and equipped status always comes from the server profile (`p.skins`, `p.skin`). A chair
  the player gets anywhere (Shop, bundles, daily or playtime rewards) appears here the next
  time the popup opens. If the popup is open when the profile updates, rebuild the grid **without** resetting the
  scroll or restarting the chair turns.
- Build each chair's `ViewportFrame` once per open, reuse cards on update, and destroy models on
  close, so opening it again and again doesn't leak.

## Motion (measured; ReduceArenaEffects turns it all off and stops the turning)

- **Open**: the popup pops from ~0.85 → 1 with a quick fade-in over ~0.15 s (1.8 → 1.9 s). The
  "Unlocked" counter fades and pops in with it (or a frame before, as in the clip).
- **Close**: instant.
- **Buttons and X**: on hover grow ~8 % and tilt ~-5° in ~0.1 s, stay tilted while hovered,
  return in ~0.1 s; press squash ~0.92. Use `PopupKit.chunky`.
- **Chairs**: a continuous slow turn (~6–8 s per turn), each card starting at a slightly
  different angle so they don't turn in lockstep.

## Done when

- [ ] The Skins tile opens CHAIR SKINS, the Shop tile and the wallet + still open the Shop, and
      only one popup is open at a time.
- [ ] Only owned chairs are shown, with nothing to buy and no prices. EQUIP uses the new
      equip-only server action (ownership checked, id validated, cooldown respected, never
      spends cash), and the UI changes only after the server confirms.
- [ ] The "Unlocked: X/Y" counter is correct. The grid handles 1 to all chairs, centring the
      last row.
- [ ] Open/close/hover timings match the numbers above, and ReduceArenaEffects turns them off.
- [ ] No real anime character names, likenesses or logos anywhere.
- [ ] The layout scales for desktop and small landscape phones, text is sized to fit its box,
      and touch targets are at least 44 px. Don't playtest or screenshot it yourself: I'll
      test it in Studio.
- [ ] `selene src` and `stylua --check src` pass. `game.md` describes the Skins tile and the
      locker (it currently says there is no separate Skins page).
- [ ] Before you start, ask me: (1) what the Skins tile badge should count, (2) whether the
      equipped chair goes first.
