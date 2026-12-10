# Prompt: remove Profile settings, add a top-bar sound on/off button

Copy everything below the line into your AI session (Claude Code, Cursor…) opened at
`C:\Users\ryanu\Documents\anime-card-game`.

---

## Task

1. **Remove the settings from the Profile popup**: the gear button, the SETTINGS sub-page, and
   every row on it (Match sound, Visual effects, Friends boost / Invite).
2. **Add one round sound button to the Roblox top bar** that toggles the game's sound **on / off**.
   It should look like the reference image I shared: a dark round button with a small speaker
   icon, sitting in the row of Roblox's own top-bar buttons (Roblox logo, menu/chat/mic pill,
   backpack…), right after them on the left.

Before you start:
1. Read `CLAUDE.md` and `game.md` ("Look & feel", "Buttons", "Motion", and the audio line in
   "Motion" that mentions Profile → Preferences). They take priority over this prompt.
2. Use the **Roblox Studio MCP**: call `list_roblox_skills` and `get_best_practices` first. Check
   current docs (`http_get`) for `ScreenGui.ScreenInsets` / `TopbarSafeInsets` (how to sit in the
   top bar row next to Roblox's buttons), `GuiService.TopbarInset`, and `SoundGroup`.
3. Use the **Blender MCP** (Blender open, addon connected) to render two small speaker icons in
   our glossy style: **sound on** (speaker with waves) and **sound off** (speaker with a red slash
   or an X). Follow the `assets/ui/` pipeline: transparent PNGs packed into a sheet, uploaded,
   asset id set in the module that owns the sheet, and commit the `.blend` and `.py`. Or add them
   to an existing sheet if that's simpler.
4. Don't playtest, screenshot or record the game to check your work: I'll test it in Studio
   myself.

## What exists today (read these first)

- `src/client/UI/ProfileView.luau`:
  - `Page` includes `"SETTINGS"`. The header has a `gear` chunky button that calls
    `showPage("SETTINGS")`.
  - `pages.SETTINGS` builds three `setting(...)` rows: Match sound (`ArenaAudio.Cycle()` /
    `GetLevel()`), Visual effects (toggles the `ReduceArenaEffects` attribute), and Friends
    boost + Invite (`callbacks.onInvite`).
  - Those buttons also appear in `allButtons`, the touch-size layout code, the
    `gear.hitbox.Visible` logic, the refresh that sets `soundButton` text, and the
    `ReduceArenaEffects` listener.
- `src/client/Controllers/LobbyController.luau`: creates `ProfileView` with `onInvite = invite`.
  `invite()` is also used by `TableWaitView`, so **keep `invite()`**; only the Profile no longer
  uses it.
- `src/client/UI/ArenaAudio.luau`: all game sound effects play through one `SoundGroup`
  (`ArenaSound`) with three levels: On 0.65, Quiet 0.30, Off 0. `Cycle()` steps through them, and
  `Play(cue)` skips when the volume is 0.
- Top bar: `LobbyController` already puts the Daily Rewards / Quests pills in a `ScreenGui` with
  `ScreenInsets = TopbarSafeInsets` (`topGui` / `pillRow`, `TopPill.luau`).
  - Note `pillsGui.Enabled = gui.Enabled`: that gui is **hidden during matches**. The sound button
    must **not** be hidden then, because matches are where the sounds play.

## Changes

### Profile: remove settings
- Delete the gear button, the `"SETTINGS"` page and type entry, the three setting rows, and every
  reference to them (`allButtons`, layout, visibility, refresh, the `ArenaAudio` require if it's
  no longer used, `onInvite` in ProfileView's callbacks). Leave no dead code.
- PROFILE / BEST 3 / COLLECTION and the ‹ back button keep working. Escape on a sub-page still
  goes back first.
- **Visual effects toggle**: with the button gone, `ReduceArenaEffects` stays unset (full effects)
  for everyone. **Don't** rip out the ~35 `ReduceArenaEffects` checks across the UI. They stay as
  they are, so the option can come back later. Say so in the PR.

### ArenaAudio: two states
- Replace the three levels with **On / Off**: On = the current 0.65 volume, Off = 0.
- Add `ArenaAudio.IsOn(): boolean`, `ArenaAudio.SetOn(on: boolean)`, `ArenaAudio.Toggle()`, and a
  `Changed` signal (a `BindableEvent`, or a callback list) so the button and anything else can
  react.
- Turning it off stops any playing sounds. Turning it on plays a short "assign" blip as feedback
  (as `Cycle()` does now).
- Remove `Cycle()` / `GetLevel()` once nothing uses them.
- Also mute any other game audio the place has (lobby music or ambience created in Studio) by
  putting it in the same `SoundGroup`, or a parent group that the toggle mutes. Check
  `SoundService` and `Workspace` in Studio with the MCP to see what exists. **Don't touch Roblox's
  own UI sounds or voice chat.**
- **Remember the choice**: ask me whether it should be per session (resets on rejoin) or saved.
  - If saved, store a `soundOff` boolean in the server profile, sent in the snapshot. The client
    applies it on load and sends a validated, rate-limited request when it changes. The PR must
    say it touches saving.

### Top-bar sound button
- A **new small client module** (for example `src/client/Controllers/SoundButtonController.luau`,
  or a `UI/SoundButton.luau` used by an existing controller) that owns its **own `ScreenGui`**:
  - `ScreenInsets = TopbarSafeInsets`, `ResetOnSpawn = false`, and a `DisplayOrder` above the lobby
    and match UI.
  - **Always enabled**, in the lobby and during matches. It must not be tied to the lobby gui's
    `Enabled` state.
- **Placement**: in the top-bar row, **left-aligned right after Roblox's own buttons** (the left
  edge of the `TopbarSafeInsets` area), vertically centred in the row, as in the reference. It must
  not overlap our Daily Rewards / Quests pills on the right. On narrow phones, keep it in the row,
  and if the pills can't fit next to it, the pills already fall back below the native controls.
- **Look**: a **round** button the same height as Roblox's top-bar buttons (read the row height
  from the `ScreenInsets` frame size, ~44 px on desktop), a dark translucent fill like Roblox's
  buttons (black at ~0.3–0.4 transparency), no outline or a very thin one. The speaker icon is
  centred at ~60 % of the button size: sound-on art when on, sound-off art when off.
- **Behaviour**: click/tap toggles `ArenaAudio`. The icon swaps immediately with a tiny pop (scale
  0.9 → 1, ~0.1 s). Hover: a slight brighten/grow (~5 %), and no tilt here, so it feels like
  Roblox's native buttons. Gamepad: selectable.
- **Tooltip / accessibility**: hovering on desktop shows a small "Sound on" / "Sound off" label
  under the button for ~1 s.

## Done when

- [ ] The Profile popup has no gear and no SETTINGS page, and nothing references them anymore.
      Invite still works from the table waiting controls.
- [ ] One round sound button in the top bar, next to Roblox's buttons, visible in the lobby **and**
      in matches. It toggles all game sound effects (and any lobby music) on/off, and the icon
      shows the state.
- [ ] `ArenaAudio` has two states and a clean API, with no Quiet level left.
- [ ] If saved: the server stores and validates `soundOff`, with a default for old profiles, and
      the PR says it touches saving.
- [ ] `ReduceArenaEffects` checks are untouched and simply stay off. The PR mentions it.
- [ ] Touch target at least 44 px. Don't playtest or screenshot it yourself: I'll test it in Studio.
- [ ] `selene src` and `stylua --check src` pass. `game.md` replaces the "Profile → Preferences …
      On, Quiet and Off" line with the top-bar sound button, and no longer mentions the
      reduced-effects option as player-facing.
- [ ] Before you start, ask me: (1) whether the sound choice is saved or per session.
