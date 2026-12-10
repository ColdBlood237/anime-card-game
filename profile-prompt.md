# Prompt: Profile popup (player card, stat tiles, Best 3 builds, Collection)

Copy everything below the line into your AI session (Claude Code, Cursor…) opened at
`C:\Users\ryanu\Documents\anime-card-game`.

---

## Task

Rebuild the **Profile** page (opened by the right-rail Profile tile) as its own popup that looks
and works like the reference clip `C:\Users\ryanu\Videos\Desktop\card-game-inspo\profile.mp4`.
It has a fixed **player card** on the left and three pages on the right:
- **PROFILE**: stat tiles, plus two clickable summary cards.
- **BEST 3**: the player's three best fighter builds.
- **COLLECTION**: index progress bars per tier.

The sub-pages are reached by clicking the summary cards, and a **‹ back** button in the header
returns to PROFILE.

Before you start:
1. Read `CLAUDE.md` and `game.md` (the Lobby, Battle, "Look & feel", "Colours", "Text",
   "Buttons", "Motion"). They take priority over this prompt. Match the reference's **layout,
   structure, behaviour and timing**, but use our own stats, wording and art.
   - `game.md` keeps card base stats on the server. BEST 3 may show the values **this player
     already saw revealed** in their own battles (the winner screen shows them too), and nothing
     else.
2. Use the **Roblox Studio MCP**: call `list_roblox_skills` and `get_best_practices` first, and
   check current docs (`http_get`) for any API you use (avatar thumbnails:
   `rbxthumb://type=AvatarBust…` / `Players:GetUserThumbnailAsync`).
3. Use the **Blender MCP** (Blender open, addon connected) for the small stat icons that don't
   exist yet (see "Art"). Follow the `assets/ui/` pipeline: transparent PNGs packed into a sheet,
   uploaded, asset id set in the module that owns the sheet, and commit the `.blend` and `.py`.
   Reuse existing icons (trophy, flame, crown, cash, title book…) from `Art.luau`, `ShopArt`,
   `OfferSlot` and `MenuTile` wherever they fit.
4. You can't play the .mp4 directly. Frames are already extracted to
   `C:\Users\ryanu\Videos\Desktop\card-game-inspo\profile_frames\`: `overview_00…07.jpg` (one
   frame every 0.5 s, timestamped) and `every_0.5s\` (single frames). Study them first.
5. Don't playtest, screenshot or record the game to check your work: I'll test it in Studio
   myself.

## What exists today (read these first)

- `src/client/Controllers/LobbyController.luau`:
  - The `opened == "Profile"` branch draws generic rows in the shared `LobbyPanel`: avatar
    headshot + name + title, wins/best streak/matches, tower floor/playtime, Friends boost +
    Invite, and a **PREFERENCES** section (Match sound, Visual effects). Those settings must not
    be lost (see "Settings").
  - The Profile tile is on the right rail, and `openPage()` routes the other popups.
- `src/client/UI/PopupKit.luau` + `ShopView`, `SkinsView`, `TitlesView`, `IndexView`: the shared
  popup pieces and patterns (fixed header, fit-to-screen `UIScale`, open pop, instant close,
  `chunky` buttons). **Build the popup from these**, so it matches the other popups.
- `src/server/Services/ProgressionService.luau`:
  - The profile has `wins`, `matches`, `streak`, `bestStreak`, `floor`, `playtime`, `title`,
    `titlesBought`, `quests`/`claims`, `cards`, `cardRewards`…
  - `Catalog.OwnsTitle(p, title)` and the snapshot sent to the client.
- `src/shared/LobbyCatalog.luau`: `Titles` (with win thresholds), `CardTiers` (C COMMON, B RARE,
  A EPIC, S LEGENDARY with targets), `Quests`.
- `src/server/Services/MatchService.luau`: at the end of a battle it knows each player's five
  assigned cards, their categories and revealed values, and the average (`view.clashes`,
  `view.result`), and calls `Progression.RecordMatch(player, won, collected, mode)`.
- `src/shared/Config.luau`: `GradeMinAverages` (S/A/B/C build grade from the average).

## What the reference shows (profile.mp4, 32 s)

| Time | What happens |
|---|---|
| 1.0 → 1.5 s | Profile tile clicked: the popup pops in, full size by ~2.0 s. |
| 2.0–12.5 s | **PROFILE page** idle. Hovering stat tiles does nothing. Hovering the **BEST 3** or **COLLECTION** card gives it a brighter yellow outline and a slight grow. |
| 12.5 → 13.0 s | Click **BEST 3 ›**: the right side swaps to the BEST 3 page. The header now reads **‹ BEST 3** with a square back button, and the left player card stays exactly where it is. |
| 13.0–18.5 s | BEST 3 idle: three ranked build rows. |
| 18.5 → 19.0 s | Click **‹**: back to PROFILE. |
| 21.0 → 21.5 s | Click **COLLECTION ›**: the COLLECTION page, then back with **‹** at 28.5 s. |
| 30.0 → 31.5 s | Hover the X (it tilts), click: the popup closes. |

Page swaps are **instant** (no slide). Only the right side and the header title change.

## Layout (design size, scaled to fit like the other popups)

- **Popup**: wide, ~75 % of screen width on desktop and ~95 % on phones, thick black/navy
  outline.
- **Header**: a **royal blue** gradient with the faint stud texture (`PopupKit.tiles`), big white
  title in FredokaOne with a navy stroke (**PROFILE** / **BEST 3** / **COLLECTION**), and the red
  square **X**. On sub-pages a dark square **‹** button sits left of the title.
- **Body**: translucent dark grey. Two columns.

### Left: player card (all pages, ~25 % width)

A blue-grey inset panel with a navy outline, holding:
- The player's **avatar bust** in a square with a **gold** border, on a blue panel with a soft
  turning **ray burst** behind it.
- The **display name** (big white outlined), with **@username** under it (small grey).
- The **equipped title** on a dark plate, in that title's own colour/gradient (from
  `LobbyCatalog.Titles` / `TitlesView`).
- **NEXT: <next title name>** (small caps), then a yellow progress bar "W/T WINS" toward the next
  wins title. At the top of the ladder it shows "MAX TITLE!" in gold.
- **PLAYING SINCE <MON YEAR>** (small grey caps). See "New saved data".

### Right: PROFILE page

- **Row 1: three big tiles**, each a vertical gradient with an icon at the top, a big number and a
  small caps label:
  - **green** WINS (trophy), **blue** WIN RATE (target, `wins / matches` as a whole %, "—" with
    0 matches), **orange** BEST STREAK (flame).
- **Rows 2–3: six small tiles** (3 × 2), each dark with a **coloured left accent bar**, a small
  icon, a tiny caps label and the value:
  - MATCHES (purple, `matches`)
  - STREAK (yellow, current `streak`)
  - RATING (orange, best build average or grade: ask me)
  - FLOOR (red, tower `floor`)
  - QUESTS (teal, quests claimed)
  - TITLES (pink, owned / total titles)
- **Row 4: two summary cards** with a gold outline, both clickable:
  - **BEST 3 ›**: a medal icon, "AVG <best average>" in gold on the right, and a small **fan of
    the five portraits** of the best build. With no builds yet: "PLAY A MATCH!" and no fan.
  - **COLLECTION ›**: a cards icon, "<collected>/<total>" in gold, and four mini cells (one per
    tier) showing "collected/total" with the tier name under each in its tier colour.

### Right: BEST 3 page

Three stacked rows, ranked **1, 2, 3** by average, each with a gold outline:
- **Left**: a **medal** (gold 1, silver 2, bronze 3) with the **average** big in gold (one
  decimal) and "AVG" under it.
- **Right**: the build's **five cards in category order** (STR, SPD, DUR, ABL, IQ, using our
  `Categories.luau` names/abbreviations). Each is a small portrait with "<CAT> <value>" on a dark
  strip on top and the card name under it.
- Empty slots (fewer than 3 builds) show a dim row: "Win more matches to fill your Best 3!".

### Right: COLLECTION page

- One **TOTAL** row (gold outline, cards icon) and one row per tier (C, B, A, S, with our names
  from `CardTiers`).
- Each row has: the name in its tier colour, a bar filled in the tier colour with the **%** in the
  middle, and "collected/total" on the right in gold.
- Data comes from `p.cards` (any count ≥ 1 counts as collected) and `PublicCardIndex` / the card
  tier per id. These are the **same numbers the Index popup shows**, so share one helper
  instead of counting twice.

## New saved data (server-authoritative; the PR must say it touches saving)

- **`p.bestBuilds`**: up to 3 builds, each `{ avg, at, cards = { { id, category, value } × 5 } }`.
  - Recorded at the end of a battle from `MatchService` for each player (pass the build into
    `RecordMatch` or a new `Progression.RecordBuild`).
  - Keep the top 3 by `avg`, and ignore an exact duplicate of a saved build.
  - Ask me whether practice and Tower battles count.
  - Validate the ids and categories, and clamp the values.
- **`p.firstSeen`**: a timestamp, set the first time a profile loads with this field missing.
  - Old players will show the month this ships, not their real first visit. Ask me if that's OK.
  - Instead, the DataStore key's creation time could be read once if available (check the docs).
- Defaults for old profiles, no overwrite after a failed load, and both fields in the client
  snapshot. The client never computes stats or builds itself.

## Settings (don't lose them)

The reference has no settings, but our Profile hosts Match sound, Visual effects and the Friends
boost/Invite row. Keep them reachable:
- A small **gear** button in the PROFILE header (left of the X) opens a **‹ SETTINGS** sub-page,
  using the same back pattern, with those rows restyled as dark rows with chunky toggle buttons.
- Ask me if you'd rather move them elsewhere (e.g. Invite to the HUD's Friends boost row).

## Behaviour

- **Open**: always on PROFILE. **Close** (X, Escape / gamepad B, opening another page): instant.
  **Escape on a sub-page** goes back to PROFILE first.
- **Summary cards**: hover adds a brighter yellow outline and grows ~3 % in ~0.1 s; click switches
  page **instantly**. **‹** switches back instantly.
- **Live updates**: if the profile updates while open (a match ends), refresh the numbers in place
  on the current page.
- The numbers on the three big tiles count up from 0 over ~0.4 s when the popup opens (ours; off
  with ReduceArenaEffects).
- The avatar loads asynchronously with a placeholder silhouette. Never block the popup on it.

## Art

- **Blender MCP**: small glossy icons for target (win rate), controller (matches), lightning
  (streak), star (rating), castle (floor), scroll (quests), tag (titles), a cards stack
  (collection), gold/silver/bronze medals with 1/2/3, and a gear. Keep them our own design and
  match the existing icon style.
- **Reuse**: trophy, flame, crown, cash and the title book already exist.

## Motion (ReduceArenaEffects turns it all off)

- **Open**: a pop ~0.6 → 1, Back ease, ~0.2–0.3 s, as in the other popups.
- **Close**: instant.
- **X, ‹, gear**: hover grows ~8 % and tilts ~-4° in ~0.1 s, stays tilted while hovered, and
  returns in ~0.1 s; press squash ~0.92 (`PopupKit.chunky`).
- Stat tiles don't react to hover. Summary cards grow slightly (above). The ray burst behind the
  avatar turns slowly.

## Done when

- [ ] The Profile tile opens the popup. PROFILE / BEST 3 / COLLECTION / SETTINGS switch as
      described, and only one popup is open at a time. The old Profile rows in `LobbyController`
      are removed, with no dead code left behind, and the sound/effects/invite settings still work.
- [ ] Every number comes from the server profile. Best builds and first-seen are recorded and saved
      on the server (validated, top 3 kept, defaults for old profiles). The PR says it touches
      saving. No unrevealed stats reach the client.
- [ ] COLLECTION numbers match the Index popup exactly.
- [ ] Open/close/hover timings match the numbers above, and ReduceArenaEffects turns them off.
- [ ] The layout scales for desktop and small landscape phones, long names shrink to fit, and
      touch targets are at least 44 px. Don't playtest or screenshot it yourself: I'll test it in
      Studio.
- [ ] `selene src` and `stylua --check src` pass. `game.md` describes the new Profile.
- [ ] Before you start, ask me:
      1. What RATING shows.
      2. Whether practice/Tower battles count for Best 3.
      3. The "playing since" approach for old players.
      4. Where the settings live.
