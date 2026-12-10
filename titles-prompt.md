# Prompt: Titles popup (unlock by wins, equip, or buy early with Robux)

Copy everything below the line into your AI session (Claude Code, Cursor…) opened at
`C:\Users\ryanu\Documents\anime-card-game`.

---

## Task

Give the left-rail **Titles** tile its own popup, **TITLES**, matching the reference clip
`C:\Users\ryanu\Videos\Desktop\card-game-inspo\titles_vid.mp4` and the still `titles.PNG` in the
same folder. It's a narrow scrolling list of title rows. Each row shows the title's name in its
own colour on the left. On the right is **EQUIP**, **EQUIPPED**, or a grey **LOCKED (N)**
(N = wins needed) next to a purple **Robux** button that buys the title right away.

Before you start:
1. Read `CLAUDE.md` and `game.md` ("Look & feel", "Colours", "Text", "Buttons", "Motion").
   They take priority over this prompt. Match the reference's **layout, structure, behaviour
   and timing**, but use **our own** title names and wording. Don't copy the reference's list of
   names.
2. Use the **Roblox Studio MCP**: call `list_roblox_skills` and `get_best_practices` first, and
   check current docs (`http_get`) for any API you use (developer products, `ProcessReceipt`).
   Create new developer products with the `rbx-open-cloud-usage` skill, or ask me to create them.
3. The popup needs no new 3D art: reuse the Robux icon already used by `PopupKit.priceBadge` /
   `ShopView`. If you do need a new icon, render it with the **Blender MCP** (Blender open, addon
   connected), following the `assets/ui/` pipeline: glossy 3D, navy outline, transparent PNG,
   packed into a sheet, uploaded, asset id set in the module that owns the sheet.
4. You can't play the .mp4 directly. Frames are already extracted to
   `C:\Users\ryanu\Videos\Desktop\card-game-inspo\titles_vid_frames\`:
   - `overview_00…04.jpg`: one frame every 0.5 s, timestamped.
   - `every_0.5s\`: single frames.
   - Cropped 0.1 s close-ups: `open_0.9-1.6s.jpg`, `equip_hover_2.8-4.0s.jpg` and
     `robux_button_7.7-9.5s.jpg`.

   Study them first. The editor zooms and pans the recording, so judge motion by the popup
   itself, not by where it sits on screen.
5. Don't playtest, screenshot or record the game to check your work: I'll test it in Studio
   myself.

## What exists today (read these first)

- `src/shared/LobbyCatalog.luau`:
  - `Titles` holds `rookie` 0, `contender` 3, `champion` 10 and `legend` 25 wins.
  - Offers can also grant a title: the VIP Pass's `contents = { { title = "vip" } }`.
- `src/server/Services/ProgressionService.luau`:
  - The `"Title"` action equips a title if `p.wins >= title.wins`, or `vip` if `p.offers.vip`.
  - `titleName()` sets the `LobbyTitle` attribute shown over the player's head.
  - The profile saves `title`.
- `src/client/Controllers/LobbyController.luau`:
  - `opened == "Titles"` currently draws generic `LobbyCards` rows in the shared `LobbyPanel`.
  - The Titles tile badge counts unlocked titles that aren't equipped.
  - `openPage()` already routes the Shop/Skins/Rewards popups and closes the others.
- `src/client/UI/PopupKit.luau`: the shared popup pieces (`chunky` button with hover grow/tilt
  and press squash, `tiles` texture, `text`, `gradient`, `stroke`, `priceBadge`, `reduced`).
  `ShopView.luau` holds the patterns to copy for the fixed header + scrolling body,
  fit-to-screen `UIScale`, open pop and instant close. **Build the popup from these** so it
  matches the Shop, Rewards and Chair Skins popups.
- Robux products: ids live in `src/shared/MatchTools.luau` (see `CashPackProductIds`, where 0
  means "not created, hide it"), and they're granted only in `CheckoutService`'s single
  `ProcessReceipt` handler, into the saved profile, once per `PurchaseId`. Follow that exact
  pattern.

## What the reference shows (titles_vid.mp4, 21 s)

| Time | What happens |
|---|---|
| 1.0 s | Titles tile clicked. |
| 1.4 → 1.6 s | The popup pops in, full size within ~0.2 s, with a slight overshoot (same family as our Shop). |
| 2.8–4.0 s | Hover **EQUIP**: it grows ~10 % and tilts ~-4° in ~0.1 s and stays tilted while hovered. The row doesn't move. |
| 4.5–5.5 s | Hover **EQUIPPED**: same tilt, but it does nothing. |
| 6.0 s, 7.7 s | Hover **LOCKED (N)**: it tilts too, but does nothing. |
| 7.9–8.9 s | Hover the purple **Robux** button: it grows and tilts more (~-8°). |
| 9.0 → 9.1 s | Click the Robux button: Roblox's purchase prompt opens for that title. The player closes it at ~10.5 s and the list is unchanged. |
| 10.5–21 s | Mouse-wheel scroll down the whole ladder, with no bounce at the ends. Every title has its own colour, higher titles look fancier, and the thresholds climb (15, 20, 30, 45, 60, 80, 105, 130, 155, 180, 215, 250, 500). |
| 18.5 s → | The last row is a **bundle-only title**: just its name in a gradient, with **no buttons** (the player doesn't own the bundle). |

## Layout (design size, scaled to fit like `ShopView`)

- **Popup**: narrow and tall, ~35–40 % of screen width on desktop (about the width of four
  buttons) and ~90 % on phones, with a thick black/navy outline. It sits centred.
- **Header**: a **light blue → cyan** gradient with the faint stud texture (`PopupKit.tiles`),
  big white **TITLES** in FredokaOne with a navy stroke on the left, and the same square **X**
  as the Shop on the right (magenta/red, white X, pink inner border).
- **Body**: translucent dark green with the faint stud texture (the lobby shows through), a
  vertical scroll list with a thin light scroll bar on the right, and no bounce.
- **Group label**: at the top, centred, **WINS** in a yellow → orange gradient with a navy
  stroke, marking the ladder unlocked by wins.
- **Row** (full width, ~70 px tall at design size, small gap between rows):
  - A dark green translucent fill with a **thick black/navy outline**.
  - **Left**: the title name, big, in FredokaOne/GothamBlack with a navy stroke, **in the
    title's own colour**. Low titles use plain colours (grey/white, light green, teal, blue…).
    Higher titles get brighter colours, gradients or a subtle shimmer. A long name drops to a
    smaller size or two lines ("The Strongest" style), and never overflows.
  - **Right**:
    - **Unlocked**: one wide lime **EQUIP** button. When equipped it reads **EQUIPPED** (still
      lime, not clickable).
    - **Locked**: a grey **LOCKED (N)** button (N = total wins needed; it wraps to two lines for
      3-digit numbers, as in the clip) plus a square **purple Robux button** with the white Robux
      icon. LOCKED does nothing when clicked.
- **Bundle-only titles** (like our VIP): listed **after** the wins ladder.
  - Not owned: the name only, no buttons, as in the clip.
  - Owned: EQUIP / EQUIPPED like the rest.
  - Ask me whether to add a small caption saying which bundle gives it.

## Our title ladder (ask me before changing saved data)

- The reference has ~15 steps; we have 4. Propose a longer ladder (**~12–15 titles**) with
  **original names** and win thresholds scaled to how fast our players win. Show me the list
  before you build it.
- Each entry in `LobbyCatalog.Titles` gets `id`, `name`, `wins`, and a style (`color`, or a
  `gradient` of 2–3 colours, plus an optional `shimmer`). The UI reads everything from there.
- **Keep the existing ids** `rookie`, `contender`, `champion`, `legend` (players have them
  saved) at the same or lower thresholds, and keep `vip`. Any new starter title must not
  un-equip anyone.

## Buying a title with Robux

- Each wins title above the free ones can have a developer product. Put the ids in
  `MatchTools.luau` as `TitleProductIds = { [titleId] = productId }`, where 0 or missing means no
  purple button for that title. Ask me which titles get one and at what Robux price.
- Clicking the purple button opens Roblox's product prompt
  (`MarketplaceService:PromptProductPurchase`, as `ToolCheckout` does). In Studio, show the
  existing "not available in Studio" toast.
- `CheckoutService` grants it: set `p.titlesBought[titleId] = true` in the saved profile, once
  per `PurchaseId` (never twice), and equip it right away. New profile field: give it a default,
  and never overwrite good data on a failed load. **The PR must say it touches saving.**
- The server's `"Title"` action allows equipping when `p.wins >= title.wins`, **or**
  `p.titlesBought[id]`, **or** a bundle grants it (`vip` via `p.offers.vip`, and any offer whose
  contents include that title). Validate that the id is a string and exists, respect the
  cooldown, and update `titleName()` / `LobbyTitle` for every title.
- Once a title is unlocked (by wins or purchase), its row shows EQUIP / EQUIPPED and the purple
  button disappears.

## Behaviour

- EQUIP sends `"Title", id` and shows a brief "…". Only after the server's update does it become
  EQUIPPED, the old one goes back to EQUIP, and the row pops (1.05 → 1, ~0.15 s). If the server
  refuses, show its toast and restore the button.
- When the popup opens, scroll so the **equipped title** is visible, near the top with one row
  above it if possible.
- When the profile updates while the popup is open (a win, a purchase), update rows in place
  without resetting the scroll. A title that just unlocked gets a short pop + sparkle (ours, not
  in the clip; off with ReduceArenaEffects).
- Keep the Titles tile badge (unlocked but not equipped). The Profile page and the overhead
  `LobbyTitle` keep showing the equipped title's name. Ask me whether the overhead label should
  also use the title's colour.

## Motion (measured; ReduceArenaEffects turns it all off)

- **Open**: a pop from ~0.6 → 1, Back ease, ~0.2 s (as in `ShopView`).
- **Close** (X, Escape / gamepad B, or opening another page): instant.
- **EQUIP / EQUIPPED / LOCKED / X**: on hover grow ~10 % and tilt ~-4° in ~0.1 s, stay tilted
  while hovered, and return in ~0.1 s. Press squash ~0.92. Use `PopupKit.chunky`.
- **Purple Robux button**: the same, but with a stronger tilt (~-8°).
- Rows never move on hover. Shimmering title names animate slowly and stop with
  ReduceArenaEffects.

## Done when

- [ ] The Titles tile opens TITLES, and only one popup is open at a time. The old generic Titles
      list in `LobbyController` is removed, with no dead code left behind.
- [ ] Every title row shows the right state (EQUIP / EQUIPPED / LOCKED (N) + Robux / bundle-only
      name), and long names never overflow.
- [ ] Equipping and Robux purchases are decided on the server (ids validated, cooldown respected,
      receipts idempotent, new profile field defaulted). The PR says it touches saving.
      Existing players keep their saved title.
- [ ] Open/close/hover timings match the numbers above, and ReduceArenaEffects turns them off.
- [ ] The layout scales for desktop and small landscape phones, and touch targets are at least
      44 px. Don't playtest or screenshot it yourself: I'll test it in Studio.
- [ ] `selene src` and `stylua --check src` pass. `game.md` describes the Titles popup, the
      ladder and Robux titles.
- [ ] Before you start, ask me:
      1. Approval of the new title names and win thresholds.
      2. Which titles can be bought with Robux, and their prices.
      3. Whether bundle-only titles get a "from VIP Pass" style caption.
      4. Whether the overhead title uses the title's colour.
