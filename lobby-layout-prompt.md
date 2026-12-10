# Prompt: tidy the lobby layout (remove the floor signs, regroup the props)

Copy everything below the line into your AI session (Claude Code, Cursor…) opened at
`C:\Users\ryanu\Documents\anime-card-game`.

---

## Task

The lobby feels messy: stands, boards and props were added one at a time and ended up
scattered. Do two things:

1. **Remove the three wayfinding floor signs**: "DUEL TABLES ↑", "CHAIR GALLERY ←" and
   "BATTLE TOWER ↗". Only the signs go. The card tables, the chair gallery (Showroom /
   chair showcase) and the Battle Tower portal all stay.
2. **Rearrange the lobby's stands, props and decorations into clear zones** with open
   walkways, so a new player walking in from the entrance immediately understands where
   to play, where to shop, where to claim rewards, and where the community stuff is.

Before you start:
1. Read `CLAUDE.md` and `game.md` (the lobby, progression and "Look & feel" sections).
   They take priority over this prompt.
2. Use the **Roblox Studio MCP**: call `list_roblox_skills` and `get_best_practices` first.
   Check current docs with `http_get` for any API you use.
3. The map lives in the place (Team Create), **not** in this repo. Some props are built by
   code at runtime (see the table below), and their positions come from the repo.
   Changes in Studio are live for my collaborators, so work in **Edit** mode, keep every
   change easy to undo, and don't delete anything except the three signs.
4. **Don't playtest, screenshot or record the game** to check your work. I'll look at it in
   Studio myself. Verify positions, clearances and overlaps with Luau queries instead.

## What's in the lobby today

The place root is `Workspace.Lobby` (it used to be `Workspace.Casino`; code still accepts
both). The floor of the hall (`Open Card Hall`) is at about Y = 1. The entrance is the
**Entry Court** on the south side (+Z). The rear wall is around Z = -50, the side walls
around X = ±76, and the ceiling is high (~26 studs).

**Built in Studio** (in the place, under `Workspace.Lobby`). Measured centres:

| Object | Where | Notes |
|---|---|---|
| `Card Tables` (6 tables, tag `GameTable`) | spread around (-7, 2, -1), 111 × 51 wide | `TableService` finds them by tag. Each has seats and a floating HUD anchored to its tabletop, so they can move freely. |
| `Battle Tower — Prism Gate` (tag `TowerPortal`) | (44, 10, -29) | `TowerService` finds it by tag. |
| `Lobby Welcome Desk` | (0, 8, -42) | |
| `Lobby Art/Wayfinding` | DUEL TABLES at (0, 2, 20), CHAIR GALLERY at (-19, 2, 27), BATTLE TOWER at (20, 2, 26) | **Remove these three.** |
| `Lobby Art/Showroom/ShowroomAnchor` | (-47, 1, 30) | Where the code builds the chair showcase (chair gallery). |
| `Lobby Art/Concourse Stations` (`Shop`, `Free`, plus a `Vote` marker in Edit mode) | Shop (-26, 3, 12), Free (28, 3, 11) | Each has a `PromptAnchor` that the code reads for the stand's position. |
| `Lobby Art/Rankings/Promenade inlay` | (-42, 0, -41), 58 × 9 | Floor strip in front of the leaderboards. |
| `Entry Court`, `Planting`, `Lanterns and Neon`, `Wall Posters`, `Mascot Murals`, `Enclosure`, `Open Card Hall` | around the hall | Decoration and architecture. |

**Built by code at runtime** (positions in the repo):

| Prop | Code | Position source |
|---|---|---|
| Stands for Skins, Shop, Free, Feedback (mailbox), Toy (foam glove), Ranks prompt | `src/server/Services/LobbyWorldService.luau`, `PANELS` table | Fixed X/Z offsets from an optional `ArenaLobbyAnchor` part (none today, so from 0,0,0), unless a Studio `PromptAnchor` exists for that stand. |
| Chair showcase (chair gallery) | `LobbyWorldService`, `buildChairShowcase` | `Showroom/ShowroomAnchor`. |
| Challenger Vote station (gate, board, pads, side sign) | `LobbyWorldService`, `buildVoteStation` | The Studio `Concourse Stations/Vote` model's pivot (about (-17, ·, -23)); the model is replaced at runtime. |
| Feedback mailbox | `LobbyWorldService`, `buildMailbox` | `PANELS` Feedback offset, (0, -23). |
| Five leaderboard monuments with podiums (cash, wins, streaks, playtime, tower) | `src/server/Services/LeaderboardService.luau` | Hard-coded row: `FIRST_BOARD_X`, `STEP`, `ROW_Z` along the rear wall (X -71 … -13, Z -44). |

Problems you'll notice: the shop props are split between the middle and the west side,
the reward stand is alone on the east, the vote station, mailbox and leaderboards crowd
the rear wall around the welcome desk, and several stand signs overlap tables or each
other from the entrance view.

## What to do

### 1. Remove the three floor signs

Delete the three children of `Lobby Art/Wayfinding` (and the folder if it's then empty).
Check that no code references them (`grep -rn "Wayfinding" src` should find nothing).

### 2. Propose a zone plan, then wait for my OK

Measure everything first: bounding boxes of every top-level model, every stand (Studio
and runtime), every sign and prompt, the walls, the entrance, the spawn location, the
lights, the planters and the posters. Then propose a layout as a **top-down plan**: an
ASCII map plus a table of each prop, its zone and its new centre. A starting point to
improve on (adjust it to the real geometry):

- **Entrance (south, Entry Court):** spawn, the Welcome Desk facing the arrivals, and a
  clear central walkway into the hall.
- **Centre: Play.** The card tables in a tidy grid around the main walkway, with even
  spacing (at least 8 studs between tables, so seated players, HUDs and prompts never
  overlap).
- **West wing: Shopping.** The Shop stand, the chair gallery / showcase and the foam glove
  stand together, so browsing and trying chairs happen in one place.
- **East wing: Rewards & challenges.** The Free gift stand next to the Battle Tower
  portal.
- **North (rear wall): Community.** The leaderboard row, the Challenger Vote station, the
  feedback mailbox and the Ranks prompt, with room to stand in front of each.
- **Decoration:** lanterns, neon and planters frame the walkways instead of blocking them.
  Murals and posters stay visible on the walls, not behind boards.

Rules for the plan:
- Leave a walkway at least 10 studs wide from the entrance to every zone, and at least
  6 studs of clear floor in front of every stand, board, pad and prompt.
- No two stands' signs or billboards may overlap when seen from the entrance or from
  normal walking distance. No prop may cover another's prompt.
- Keep things in the hall: nothing inside walls, floating or sunk into the floor (use the
  floor height, ~Y = 1).
- Prefer symmetry and straight lines; group by purpose.

Ask me to approve or change the plan before moving anything.

### 3. Move things, keeping positions editable in Studio

- **Studio-built props:** move them with `PivotTo` in Edit mode. Keep their names,
  hierarchy and tags.
- **Code-built props:** don't just change hard-coded numbers. Give each one a **Studio
  anchor part** that designers can move later, and have the code read it, with the
  current numbers as the fallback when the anchor is missing:
  - stands: reuse the existing `Concourse Stations/<Page>/PromptAnchor` pattern, and add
    anchors for the stands that don't have one yet (Skins, Feedback, Toy, Ranks);
  - leaderboards: an anchor for the start (and direction) of the row instead of
    `FIRST_BOARD_X` / `ROW_Z`, keeping each podium to the right of its board;
  - Challenger Vote: keep using the `Concourse Stations/Vote` pivot;
  - chair showcase: keep `Showroom/ShowroomAnchor`.
  Anchors are invisible, anchored, non-colliding parts (`Transparency = 1`,
  `CanCollide/CanQuery/CanTouch = false`), named clearly, in `Lobby Art`.
- Rotate stands to face the walkway they're reached from (today most face +Z).
- Keep every stand's prompt reachable: the server checks distance from the stand, and
  the leaderboard and vote code place prompts relative to their own parts.

### 4. Keep it safe

- Before moving anything, duplicate `Workspace.Lobby` into `ServerStorage` as
  `LobbyBackup_<date>` so the old layout can be restored. Tell me it's there; I'll delete
  it when I'm happy.
- Don't change gameplay rules, prices, rewards or UI. This task is placement only.
- Save the place when done (Studio `save_place`), and say so.

## Done when

- [ ] The three floor signs are gone; the tables, chair gallery and Battle Tower portal are
      untouched apart from placement.
- [ ] I approved the zone plan, and the lobby matches it.
- [ ] Every code-built prop reads its position from a Studio anchor (with the old numbers
      as the fallback), so I can move things in Studio without code changes.
- [ ] A Luau check confirms: no overlapping stands/boards/signs, walkways ≥ 10 studs,
      ≥ 6 studs of clear floor in front of every interactive thing, nothing below the
      floor or inside a wall. Report the numbers.
- [ ] `LobbyBackup_<date>` exists in `ServerStorage`, and the place is saved.
- [ ] `selene src` and `stylua --check src` pass, and `rojo build` succeeds.
- [ ] `game.md` describes the lobby zones and the anchor parts (replacing the
      `ArenaLobbyAnchor` note if it no longer applies).
- [ ] Don't playtest or screenshot it: I'll check it in Studio myself.
- [ ] Before you start, ask me: (1) confirm only the three floor signs are removed, not the
      chair gallery, tables or tower themselves; (2) whether the Welcome Desk should stay
      by the entrance or on the rear wall.
