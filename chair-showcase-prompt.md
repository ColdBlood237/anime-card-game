# Prompt: Make cash-priced chairs available anytime

Copy this task into the Anime Card Game Build chat opened at
C:\Users\ryanu\Documents\anime-card-game.

---

The nine redesigned chairs are already saved in the main Anime Card Game
experience as Studio version 167. Keep their models, animations, colors, and
showcase layout. This task changes chair availability only.

Read CLAUDE.md and game.md. Work in the main Anime Card Game experience,
place ID 140642026356372. Confirm the ID using Roblox Studio MCP.

## Availability and UI

- Make cash-priced chairs available anytime in both the showcase and the Shop.
  Remove rotating stock checks from the server purchase flow and the matching
  filters and out-of-stock states from the UI.
- Replace the showcase countdown with a static SKINS sign. Remove any remaining
  chair stock countdown from the Shop. Remove rotation state and refresh
  polling that are used solely for chair stock.
- Keep existing prices, catalog IDs, owned and equipped state, and any separate
  bundle or reward unlock requirements.

## Walk-up purchases

Keep the existing chair proximity prompts and per-player approach highlight.
Show Buy for $X, Equip, or Equipped using the player's actual state. Reuse the
server purchase and equip logic, including distance and match-state checks for
walk-up interactions and server validation of price, cash, ownership, and cooldown.

Update game.md to describe the new availability rules. Sync and save to the
main experience in Studio. I’ll handle testing and publishing.

