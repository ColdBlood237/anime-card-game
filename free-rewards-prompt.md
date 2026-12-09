# Prompt: FREE button → three-tab rewards popup (Daily / Group / Playtime)

Copy everything below the line into your AI session (Claude Code, Cursor…) opened at
`C:\Users\ryanu\Documents\anime-card-game`.

---

## Task

Rebuild the rewards popup that the left-rail **FREE** tile opens so it works and looks like
the reference clip `C:\Users\ryanu\Videos\Desktop\card-game-inspo\free_vid.mp4`. The popup
gets **three tabs, DAILY, GROUP and PLAYTIME**, each with its own page, header and motion.
The reference stills are `free.PNG` (Group page) and `free2.PNG` (Playtime page) in the same
folder.

Before you start:
1. Read `CLAUDE.md` and `game.md` (especially "Look & feel", "Colours", "Buttons", "Motion").
   They take priority over this prompt. Match the reference's **layout, structure, behaviour
   and timing**, but use **our** palette, our own Blender-rendered icons and our own wording.
   Never copy the reference's art, mascots or exact text. Our currency is **cash ($)**, not "BUX".
2. Use the **Roblox Studio MCP**: call `list_roblox_skills` and `get_best_practices` first,
   and look up current docs (`http_get`) for every Roblox API you use (see "APIs to verify").
3. Use the **Blender MCP** (Blender must be open with the addon connected) for every new icon.
   Follow the existing pipeline in `assets/ui/` (`offer_icons.py`, `lobby_icons.py`,
   `ui-art.blend`): glossy chunky 3D, navy outline, rendered to transparent PNG, packed into a
   sheet, uploaded, asset id set in the Luau module that owns the sheet.
4. You can't play the .mp4 directly (the in-app browser and headless Chrome can't decode it).
   Frames were already extracted to
   `C:\Users\ryanu\Videos\Desktop\card-game-inspo\free_vid_frames\`:
   `overview_00…06.jpg` (one frame every 0.5 s, timestamped), `every_0.5s\` (single frames),
   and 0.1 s close-ups of each interaction (file names give the time range). Look at them
   before you design anything. To grab more frames, run `grab_frames.ps1` there
   (`-Src <mp4> -Out <dir> -Step 0.1 -From 13.5 -To 14.7`). It uses the Windows media API,
   so it needs no ffmpeg.

## What exists today (read these first)

- `src/client/UI/DailyRewardsView.luau`: the current popup, with two tabs (`daily`, `playtime`),
  an orange header, a day-card track, a CLAIM button, the `chunky()` button helper (hover
  grow/tilt, press squash), and open (0.22 s Back) and close (0.14 s) motion. Reuse what
  fits and replace the rest. Its header comment documents motion measured from an earlier
  clip, so keep that kind of comment up to date.
- `src/client/Controllers/LobbyController.luau`: the `TILES` table (the FREE tile is
  `page = "Free"`), `openPage()` (maps "Daily" to the daily tab and "Free" to the playtime tab),
  the `dailyView` callbacks, the FREE badge (`menuTiles.Free.SetBadge`), the top-bar
  "Daily Rewards" pill and its badge.
- `src/server/Services/ProgressionService.luau`: the `LobbyRequest` actions `"Daily"` and
  `"Gift"`, the profile fields (`lastDaily`, `dailyStreak`, `lastGift`, `playtime`), the
  per-session `record.gift`/`record.joined`, the snapshot sent to the client (`gift`, `giftAt`),
  saving and the action cooldown.
- `src/shared/LobbyCatalog.luau`: `Settings` (`dailyCash`, `giftSeconds`…) and `DailyReward()`.
- `src/server/Services/CheckoutService.luau`: the **only** `MarketplaceService.ProcessReceipt`
  handler (tool credits and the tower skip). New Robux products must be routed through it,
  not given a second handler. Product ids live in `src/shared/MatchTools.luau`.
- `src/client/UI/OfferSlot.luau`, `MenuTile.luau`, `Art.luau`, `Style.luau`, `Theme.luau`:
  image atlases, text helpers and colours to reuse.
- In Studio (Play mode) the live instances are `PlayerGui.ArenaLobby.Menu.Free`,
  `PlayerGui.ArenaLobby.DailyRewards` and `PlayerGui.TopBarPills.Pills.DailyRewards`.

## What the reference shows (timeline of free_vid.mp4, 31 s)

| Time | What happens |
|---|---|
| 0.0–4.6 s | Popup open on **PLAYTIME**. The countdowns tick every second ("7:02 played" → "7:06 played", each card's timer goes down). |
| 4.6–4.8 s | Cursor on the red **X**: it grows and tilts. |
| 4.9 s | Click X: the popup is **gone on the next frame** (no visible shrink). |
| 6.2 s | Popup opens straight onto **GROUP**, full size within ~0.1 s. |
| 9.1–9.3 s | Click **DAILY** tab: the popup disappears for one frame, then **re-pops small → full** in ~0.1–0.15 s, now showing the Daily page. |
| 9.5–13.5 s | Daily page idle; the "time left" pill ticks down. Hovering a bottom tab grows it slightly. |
| 13.7–14.2 s | Click **GROUP** tab: Group page pops in and **fades from ~50 % to opaque** over ~0.2 s. |
| 17.0 s | Hover **CLAIM!** on Group: the button grows ~8 % and tilts ~-4°. Clicking it gives no visible change (not in the group or not liked yet). |
| 18.0–18.3 s | Click **PLAYTIME** tab: same pop-in. |
| 19.5–22.0 s | Cursor slides across the Playtime cards: **the card under the cursor grows ~6 % and lifts**, and the others stay put. |
| 24.4–25.0 s | Hover **SKIP ALL**: it grows and tilts ~-4° and stays tilted while hovered. |
| 25.3–26.0 s | Click SKIP ALL: Roblox's **Robux purchase prompt** opens ("Skip all Playtime Rewards"). The player closes it and the popup is unchanged. |
| 28.0 s→ | Back to GROUP. CLAIM! hover tilt again at 29.0 s. |

**Not visible in the clip:** the FREE tile itself and the moment it is clicked, because the
recording is zoomed in on the popup. Our rule: **FREE opens the popup on the first tab with
something claimable, checked in the order PLAYTIME → GROUP → DAILY; if nothing is claimable,
on the last tab the player used this session (PLAYTIME the first time).** The top-bar
"Daily Rewards" pill always opens DAILY. Keep the FREE badge: it counts everything claimable
across the three tabs.

## Shared shell (all three tabs)

- One centred popup, built at a fixed design size and scaled with `UIScale` (as today), ~72 %
  of screen width on desktop and ~95 % on phones, with the tab row under it inside the safe area.
- **Header bar** across the top: a tab-specific gradient with a faint raised-tile/stud texture
  (the current `Tiles` grid works), a thick navy outline, a big FredokaOne title with a navy
  stroke, a small subtitle under it, and a **red square X** on the right (white X, navy outline).
- **Body** under the header with a thick navy outline. The look depends on the tab (below).
- **Tab row** below the popup: three chunky green buttons, each with a small 3D icon on the
  left: **DAILY** (calendar), **GROUP** (two-person silhouette), **PLAYTIME** (alarm clock).
  The selected tab is lighter green with a **yellow outline**; the others are darker green
  with a navy outline.
- Close with the X, with Escape / gamepad B, or by opening another HUD page. Clicking outside
  does nothing (as in the reference).

## Tab 1: DAILY (`overview_02.jpg`, `overview_03.jpg`)

- Header: orange→red gradient, title **DAILY REWARDS**. To its right sits a tilted (~-8°)
  outlined label like "GET NOTIFIED", in our own words, plus a yellow **bell** button. The bell
  calls Roblox's experience-notification opt-in prompt (verify the API, see below). If the
  player is already opted in or the prompt isn't available, hide the bell and the label.
- Body: translucent dark panel; the lobby shows through.
- **Day track**: one horizontal scrolling row of day cards (about 4½ visible, peek at the next)
  with a thin light scroll bar under it, stopping dead (no elastic). Each card has
  **"DAY N"** on top in big outlined text overlapping the top edge, the reward art in the
  middle, and the reward caption in lime at the bottom ("$150", "$250"…). One day in the week
  should be a **special non-cash reward** on a teal **ray burst**, like the reference's chair
  day: use one of our chair skins from `LobbyCatalog.Skins` if the server can grant it safely,
  otherwise a bigger cash chest. Claimed days are dark silhouettes. Today glows.
- **Bottom row** of three: blue **SKIP DAY** (left), a grey pill with the **countdown to the
  next UTC day** (`HH:MM:SS`, ticking), and yellow **CLAIM ALL!** (right). The two Robux
  buttons carry a small Robux-price badge on their top-right corner. When today's reward is
  claimable, the centre pill becomes a lime **CLAIM** button.
  - SKIP DAY = Robux developer product: unlocks the next day now. CLAIM ALL = Robux developer
    product: claims every remaining day of this week. Both are **server-granted only through
    `CheckoutService`'s receipt handler** and must be idempotent per `PurchaseId`.
  - If we decide not to sell these yet, keep the layout but hide both buttons behind a
    `Config` flag. Ask me which.

## Tab 2: GROUP (`free.PNG`, `overview_01.jpg`)

- Header: **yellow/gold** gradient, two-person icon, title **GROUP REWARD**, subtitle
  "Like + Join = free cash!" (or our own wording).
- Body: bright blue with a soft **light ray burst** behind the reward, slowly turning (off with
  ReduceArenaEffects).
- Top line, big outlined: "Like the game & join the group!" (our wording is fine).
- Middle row: **[LIKE card] + [JOIN card] = [reward]**. Each card is a dark-blue rounded
  square with a glossy 3D mascot icon and a label with a small icon (thumbs-up "LIKE",
  person "JOIN"). The reward is a big 3D **chest with cash stacks**, with **$250** in lime under it.
- Big green **CLAIM!** button, centred at the bottom.
- Behaviour (server-authoritative, once per account, saved in the profile):
  - Clicking the **JOIN card** opens Roblox's in-game join-group prompt for our group (verify the
    current API). Clicking the **LIKE card** shows a short hint ("Tap 👍 on the game page!"):
    Roblox gives no API that tells a game whether a player liked it, so **the reward only checks
    group membership**. Optionally also offer the favourite prompt.
  - CLAIM! asks the server, and the server checks membership with
    `Player:IsInGroupAsync(GroupId)` (pcall; verify the current name of the call). If the player
    is a member, it grants $250, saves `groupClaimed = true` and the button becomes a grey
    "CLAIMED ✓". Otherwise it sends a toast ("Join the group first!") and the JOIN card pulses.
  - Put `GroupId` and the reward amount in `src/shared/Config.luau` / `LobbyCatalog.Settings`.
    If no group id is set, the tab shows "Coming soon" and CLAIM! is disabled. Ask me for the
    group id.

## Tab 3: PLAYTIME (`free2.PNG`, `overview_00.jpg`, `overview_04.jpg`)

- Header: **blue** gradient, alarm-clock icon, title **PLAYTIME REWARDS**, subtitle
  **"Resets in H:MM:SS"** (time to the next UTC midnight, ticking).
- Body: translucent dark navy.
- **Progress track** along the top: a dark bar with one square node above each card. Filled
  green up to the current playtime; claimed nodes show a green ✓.
- **Six tier cards** in one row, left to right, each with a coloured frame, 3D art in an inner
  square, the reward amount in lime (big), the required time in white (small), and a **timer
  bar** at the bottom:
  - Locked: a padlock on the art's bottom-right corner. The timer bar shows a lock icon and the
    time left (`M:SS` or `H:MM:SS`), and fills orange left→right as time passes.
  - Ready: glowing yellow outline, the bar becomes a lime **CLAIM** button, and the card bobs gently.
  - Claimed: whole card greyed and dimmed, the bar reads "✓ CLAIMED".
  - Colours: tiers 1–4 blue, tier 5 **purple** with a pink corner ribbon "+BONUS!", tier 6
    **orange/brown** with a yellow corner ribbon "+CHAIR!" (it also grants a chair skin, if
    the server can grant one safely).
  - The reference ladder is 5 min $200, 10 min $500, 15 min $500, 30 min $1K, 1 h $5K,
    2 h $10K. That is far richer than our economy (daily is $150–300, the gift is $100), so
    **put the ladder in `LobbyCatalog.Settings.playtimeTiers`** (minutes + cash + optional
    extra) and propose scaled numbers. Ask me before you finalise them.
- Bottom-left: stopwatch icon + **"M:SS played"** (today's playtime, ticking). Bottom-centre:
  yellow **SKIP ALL** button = Robux developer product that unlocks every remaining tier today
  (granted through `CheckoutService`, idempotent).
- Server rules: playtime counts **today (UTC)**. Store `playtimeDay` + `playtimeToday` + a
  claimed-tiers set in the profile, reset when the UTC day changes, and keep counting across
  rejoins the same day. Each tier is claimed separately via a new `LobbyRequest` action
  (e.g. `"Playtime", tierIndex`). Validate the type and range, check
  `playtimeToday >= tier.minutes*60` on the server, respect the existing action cooldown, and
  keep existing profiles loading (defaults for the new fields, never overwrite on failed load).
  This **replaces the old one-shot "Gift"**: migrate or retire it so the old gift can't also be
  claimed.

## Motion (measured from the clip; Reduced effects turns all of it off)

- **Open** (FREE / pill): the popup appears in ≤ 0.1 s, scale ~0.85 → 1 with a slight Back ease,
  plus a quick fade-in of the whole popup (use a `CanvasGroup` so transparency fades together).
- **Tab switch**: the old page vanishes and the whole popup **re-pops**, scale ~0.85 → 1 plus
  fade 50 % → 0 % over ~0.2 s. The tab row stays put.
- **Close** (X): hide at once (≤ 1 frame of fade). Drop the current 0.14 s shrink.
- **Buttons** (X, CLAIM!, SKIP…, CLAIM ALL!, bell): on hover grow ~8 % and tilt ~-4° in ~0.08 s,
  no overshoot, and stay tilted while hovered; press squash ~0.92 → back. The existing
  `chunky()` already does this, so keep it.
- **Tabs**: hover grow ~6 %, no tilt.
- **Playtime cards**: hover grow ~6 % and lift a few px in ~0.08 s, only the one under the cursor.
- **Ray bursts** (Group reward, Daily special day): slow continuous spin (~9 s/turn).
- **Claim feedback** (not in the clip, ours): cash amount pops and counts up, card stamps
  "CLAIMED", and confetti/sparkle only if ReduceArenaEffects is off. It plays only after the
  server's update confirms the claim.

## Icons to render in Blender (our own designs, transparent 512 px)

Calendar, two-person group silhouette, alarm clock, stopwatch, padlock, bell, thumbs-up
mascot (LIKE), cheering mascot (JOIN), chest with cash stacks (Group reward), single and
double cash stacks, gold chest (tiers 4–5), plus the existing chair render for the chair tier.
The mascots must be **our own character**, not the reference's blue emoji. Pack them into a
sheet, upload it, add the asset id in one place, and commit the `.blend` and the `.py` like the
existing icon scripts.

## APIs to verify in the current Roblox docs before you use them

Joining a group from inside the game (prompt), `Player:IsInGroupAsync` (or its current name),
the favourite prompt (`AvatarEditorService`), the experience-notification opt-in prompt
(`ExperienceNotificationService`), and `MarketplaceService.PromptProductPurchase` /
`ProcessReceipt` (already used in `CheckoutService`). Create the new developer products
(Skip Day, Claim All, Skip All Playtime) with the `rbx-open-cloud-usage` skill, or ask me to
create them, and put their ids next to the existing ones in `MatchTools.luau` (or a new shared
`Products.luau`).

## Done when

- [ ] FREE opens the popup on the right tab (rule above). The pill opens DAILY. Tabs switch
      with the pop + fade. X closes instantly. All of this is checked in a Studio playtest
      with `screen_capture` / `video_capture` and compared side by side with the reference frames.
- [ ] Each page matches the reference layout on desktop **and** on a small landscape phone
      (Device Simulator, `rbx-device-simulator-lua` skill). Text never overflows its box.
- [ ] Group CLAIM works only for group members, once per account. Playtime tiers unlock from
      real playtime, survive a rejoin the same day and reset at UTC midnight. Daily still works
      as before.
- [ ] Every reward and purchase is decided on the server. Remote arguments are validated and
      rate-limited. New profile fields have defaults. The PR says that it **touches saving**.
- [ ] Robux buttons open the product prompt and grant through `CheckoutService` (tested in a
      private published build. In Studio they show a "not available in Studio" toast, like the
      tool credits do).
- [ ] ReduceArenaEffects turns off all non-essential motion.
- [ ] `selene src` and `stylua --check src` pass. `game.md` and `PLAN.md` describe the three tabs.
- [ ] Before you start, ask me: the group id, the playtime cash ladder, and whether Skip Day,
      Claim All and Skip All are sold now or hidden behind a flag.
