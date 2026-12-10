# Prompt: restyle the Shop like the reference

Copy everything below the line into your AI session (Claude Code, Cursor…) opened at
`C:\Users\ryanu\Documents\anime-card-game`.

---

## Task

Rebuild the **Shop** page so it looks and moves like the reference clip
`C:\Users\ryanu\Videos\Desktop\card-game-inspo\shop_vid.mp4` and the still `shop.PNG` in the
same folder. It should be one popup with a single long scrolling list split into titled
sections, with big illustrated bundle rows and 2-column item cards, each with a green price
button.

Before you start:
1. Read `CLAUDE.md` and `game.md` ("Look & feel", "Colours", "Text", "Buttons", "Motion", and
   the chair section). They take priority over this prompt. Match the reference's **layout,
   structure, behaviour and timing**, but use **our own** items, names, icons and wording.
   - The reference sells chairs named after real anime characters. **Never** use those names,
     likenesses or logos. Use our original chairs from `LobbyCatalog.Skins` /
     `assets/ui/lobby-chairs.blend`.
   - Our shop currency is **in-game cash ($)**. Only the Match Tools credit costs Robux. Price
     buttons show our cash icon + amount. The Robux icon appears only on Robux items.
2. Use the **Roblox Studio MCP**: call `list_roblox_skills` and `get_best_practices` first, and
   check current docs (`http_get`) for any API you use.
3. Use the **Blender MCP** (Blender open, addon connected) for every new icon or render. Follow
   the pipeline in `assets/ui/` (`offer_icons.py`, `lobby_icons.py`, `lobby-chairs.blend`):
   glossy chunky 3D, navy outline, transparent PNG, packed into a sheet, uploaded, asset id set
   in the Luau module that owns the sheet.
4. You can't play the .mp4 directly (the in-app browser and headless Chrome can't decode it).
   Frames are already extracted to
   `C:\Users\ryanu\Videos\Desktop\card-game-inspo\shop_vid_frames\`:
   `overview_00…04.jpg` (one frame every 0.5 s, timestamped), `every_0.5s\` (single frames), and
   0.1 s close-ups `open_…`, `close_…`, `reopen_…` and `price_hover_…`. Study them first. For
   more frames, run `..\free_vid_frames\grab_frames.ps1 -Src <mp4> -Out <dir> -Step 0.1 -From 9 -To 10`
   (it uses the Windows media API, so no ffmpeg is needed).

## What exists today (read these first)

- `src/client/Controllers/LobbyController.luau`:
  - The Shop is drawn by the shared `LobbyPanel` modal (`panel`, `header`, `heading`, `list`).
  - The `opened == "Shop"` branch of `render()` lists `Catalog.Offers` as `LobbyCards.Entry`
    rows with a `$price` / Owned action that fires `request:FireServer("Buy", id)`.
  - `shopToolsOnly` + the purple **TOOLS** header button switch the page to the Match Tools
    credit (Robux, via `ToolCheckout`).
  - `focusOffer` highlights and scrolls to an offer when the Shop is opened from the right-rail
    `OfferSlot`s (`openOffer`).
  - The wallet's green **+** (`shopPlus`) and the left **Shop** tile also open it.
  - The separate **Skins** page lists `Catalog.Skins` with `ViewportFrame` chair previews and
    rotating stock (`state.stock`, `state.refresh`).
- `src/shared/LobbyCatalog.luau`: `Offers` (starter, duo, doubleCash, doubleWins,
  doubleStreak, vip), `Skins`, `GetStock`.
- `src/server/Services/ProgressionService.luau`: `buy()` (skins need to be in stock and
  affordable; offers are one-time or boosts) and the action cooldown. The server already
  decides everything, so **keep it that way**.
- `src/client/UI/LobbyCards.luau`, `OfferSlot.luau` (`OfferSlot.Image`, offer atlas),
  `MenuTile.luau`, `Art.luau`, `Style.luau`, `Theme.luau`, `ToolCheckout.luau`.
- `src/client/UI/DailyRewardsView.luau`: the newer rewards popup with its own header, tiled
  texture, `chunky()` button (hover grow + tilt, press squash), `UIScale` fit-to-screen and
  ReduceArenaEffects handling. **Reuse these pieces** (move shared helpers into a small UI
  module rather than copying them), so the Shop and Rewards popups feel like one family.

## What the reference shows (shop_vid.mp4, 22 s)

| Time | What happens |
|---|---|
| 0.5 s | Shop already open at the top: "- PACKS & CHAIRS -". |
| 1.7 → 1.8 s | Click the X: the popup is **gone on the next frame**, with no shrink. |
| 3.7 → 3.9 s | Shop reopens: it **pops from ~60 % to full size** in ~0.2 s with a slight Back overshoot (3.8 s is a touch bigger than 3.9 s). |
| 4.5–8.5 s | Mouse-wheel scroll down through the bundles. The list scrolls under the fixed header, and the right-edge scroll bar moves. |
| 9.3–10.2 s | Hover a **price button**: it grows ~10 % and tilts ~-4° in ~0.1 s, stays tilted while hovered, and snaps back in ~0.1 s when the cursor leaves. The cards themselves don't move. |
| 8.5–15 s | "- CHAIR SKINS -" section: 2-column cards. An odd last card is **centred** on its own row (14.5 s). |
| 15–19 s | "- GAMEPASSES -" section: 2-column cards with a big icon and a short benefit line. |
| 19–22 s | Last section, "- BUXS -" (currency packs): 2-column green cards with cash stacks and chests; the two big packs carry tilted rainbow "MOST POPULAR!" / "BEST DEAL!" tags. |

## Layout (design size, scaled to fit like `DailyRewardsView`)

- **Popup**: ~72 % of screen width on desktop, ~95 % on phones, almost full height. Thick navy
  outline, rounded corners.
- **Header bar**: hot pink → red gradient with a faint raised-tile/stud texture (the `Tiles`
  grid in `DailyRewardsView`), big white **SHOP** in FredokaOne with a navy stroke on the left,
  and a square **X** on the right (magenta/red fill, white X, light pink inner border, navy
  outline). The header stays fixed while the list scrolls.
- **Body**: translucent dark green-grey panel (the lobby shows through) with the same faint stud
  texture. A thin light **scroll bar** sits on the right edge. Scrolling has no elastic bounce
  past the ends.
- **Section titles**: centred, big white outlined text written as `- TITLE -`, with generous
  space above and below.
- **Bundle row** (full width), one per bundle:
  - A tinted panel with a thin **gold outline**; each bundle gets its own tint (olive/gold,
    sky blue, pink/purple, amber…).
  - The bundle name at top-left in big text. The starter pack's name uses a **rainbow
    gradient**; others are yellow/orange, also with a gradient.
  - Below: **[item] + [item] + [item]**. Each item is a 3D render with a small caption under it
    in lime/white ("$500", the chair name, the title name). The "+" signs are big white
    outlined pluses.
  - The right side holds an optional tilted (~-8°) yellow tag, like "~~149~~ VALUE" (a
    struck-through bigger number) or a short selling line such as "HAS COOL EFFECTS" or
    "ANIMATED WINGS" in our wording. Under it is the **price button**.
- **Item card** (half width, 2 columns, odd last card centred):
  - A tinted card (blue/purple for chairs and passes, green for cash) with a soft ray burst
    behind the art.
  - The name at top-left in two lines (first word white, second yellow, or fully coloured).
  - The art on the left. A short benefit line on the right, in yellow/orange outlined text
    ("LEGENDARY CHAIR SKIN", "DOUBLE WIN STREAK"…).
  - The price button at bottom-right.
- **Price button**: lime-green gradient, navy outline, the currency icon in a white circle on the
  left, the amount in big white outlined text. When owned it becomes grey "OWNED" (or
  "EQUIPPED"), and when you can't afford it, it shows the price in red text. Hover and press as
  above.

## Our sections (map our catalogue onto the reference's four)

1. **- BUNDLES -** (the reference's "Packs & Chairs"): bundle rows for `starter`
   (cash + Thunder Ronin chair + a title, with a struck-through "value" tag computed from the
   parts' prices), `duo` (Ember Sentinel + Eclipse Mage), and `vip` if it reads better as a
   bundle (VIP title + Solar Captain chair). Use the real contents from `LobbyCatalog` and
   `buy()`. Add a `contents` list (and an optional `tag`) to each offer in `LobbyCatalog.Offers`
   so the UI never hard-codes them.
2. **- CHAIR SKINS -**: 2-column cards for `Catalog.Skins`, with a live 3D chair preview
   (reuse the Skins page's `ViewportFrame` + `ChairModels.Create`, give it a slow turn, and
   stop it when ReduceArenaEffects is on, or use a Blender render if the viewport is too heavy
   on phones). Keep our rules: out-of-stock skins show "OUT OF STOCK" plus the "Fresh stock in
   M:SS" countdown in the section title line; owned skins show **EQUIP**, the equipped one shows
   **EQUIPPED**.
3. **- BOOSTS -** (the reference's "Gamepasses"): 2-column cards for `doubleCash`,
   `doubleWins`, `doubleStreak`, and `vip` if it's not in Bundles. Use big icons (cash stack,
   trophy, flame, crown) and a one-line benefit from `description`. These are cash items, not
   real Roblox game passes, so don't call the section "Gamepasses".
4. **- MATCH TOOLS -** (in the reference's last slot): the Robux **Match Tool Credit** card
   (`ToolCheckout`), showing the Robux icon on its price button and the owned-credit count.
   This **replaces the purple TOOLS header button and `shopToolsOnly`**: remove them, and send
   anything that opened the tools view to this section instead.
   - The reference's last section sells currency packs for Robux. We don't sell cash for Robux
     today, so **don't add packs unless I say so** (ask me). If I say yes, they are developer
     products granted only through `CheckoutService`'s single `ProcessReceipt`, idempotent per
     `PurchaseId`.

Also keep these working:
- The Shop tile, the wallet **+** and the rail offers open the Shop. `focusOffer` still scrolls
  to and highlights the chosen card (a yellow outline that pulses once).
- Open the Shop at the top otherwise, and remember the scroll position while it stays open.
- Ask me whether the separate **Skins** tile should stay as it is or open the Shop scrolled to
  CHAIR SKINS (`game.md` lists Skins as its own page today).

## Motion (measured; ReduceArenaEffects turns it all off)

- **Open**: scale ~0.6 → 1 with a Back ease in ~0.2 s, slight overshoot. Use a `UIScale` on the
  popup. This replaces the current 0.94 → 1 entrance for the Shop.
- **Close** (X, Escape / gamepad B, or opening another page): hide immediately.
- **Price buttons and X**: on hover grow ~10 % and tilt ~-4° in ~0.1 s, no overshoot, stay
  tilted while hovered, and return in ~0.1 s. Press squash ~0.92 → back. The hitbox never moves,
  only the inner visual (as `chunky()` does).
- Cards don't move on hover. The ray bursts behind art turn slowly (~9 s per turn).
- **Purchase feedback** (ours; the clip shows none): after the server confirms, the card's
  button flips to OWNED/EQUIPPED with a quick pop and the wallet cash counts down. A failure
  shows the server's toast. **Never** change the UI before the server answers.

## Icons and renders to make in Blender (our own designs, transparent 512 px)

Cash stack (small) and cash chest (big), a title/book icon for titles, the VIP crown, the
trophy (2× wins), the streak flame, a 2× cash badge, the tool-credit icon, a currency icon for
the price buttons, the Robux-style icon only if the existing one isn't usable, and a front ¾
render of each original chair (from `lobby-chairs.blend`) for bundle rows. Reuse existing atlas
cells where they already fit. Commit the `.blend` and the `.py` like the existing icon scripts.

## Done when

- [ ] The layout follows the reference and scales for desktop and small landscape phones. Text
      is sized to fit its box, and touch targets are at least 44 px. Don't playtest or screenshot
      it yourself: I'll test it in Studio.
- [ ] Every item buys/equips through the existing server `Buy` action. Owned, equipped,
      out-of-stock and can't-afford states are correct. Match Tool Credits still open the Robux
      prompt (a "not available in Studio" toast in Studio).
- [ ] The TOOLS toggle is gone, with no dead code left behind. `focusOffer` scrolling works.
- [ ] Open/close/hover timings match the numbers above, and ReduceArenaEffects turns them off.
- [ ] No real anime character names, likenesses or logos anywhere.
- [ ] `selene src` and `stylua --check src` pass. `game.md` describes the new Shop.
- [ ] Before you start, ask me: (1) should we sell cash packs for Robux, (2) should the Skins
      tile merge into the Shop, (3) does VIP go in Bundles or Boosts.
