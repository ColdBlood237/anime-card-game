# Project rules for AI assistants

This is a Roblox game built by 3 people who each work with an AI (Claude, Cursor, etc.).
Scripts live in this repo and are synced into Studio with Rojo. The map, models and
UI layout are built in Studio (Team Create) and are NOT in this repo.
Copy these rules into `.cursorrules` / `AGENTS.md` if your tool reads a different file.

**Read `game.md` first**: it describes the game we are building, the first-release scope
and the open design questions.

## Layout

| Repo path            | In Studio                                      | Runs on |
|----------------------|------------------------------------------------|---------|
| `src/server/`        | `ServerScriptService.Server`                   | server  |
| `src/server/Services/` | one ModuleScript per server system           | server  |
| `src/server/Data/`   | server-only data (card stats): clients can't read it | server  |
| `src/client/`        | `StarterPlayer.StarterPlayerScripts.Client`    | client  |
| `src/client/Controllers/` | one ModuleScript per client system        | client  |
| `src/client/UI/`     | reusable UI pieces (e.g. `CardView`)           | client  |
| `src/shared/`        | `ReplicatedStorage.Shared`                     | both    |
| `src/remotes/`       | `ReplicatedStorage.Remotes`                    | both    |
| `src/first/`         | `ReplicatedFirst.LoadingScreen` (one LocalScript: the loading screen) | client |

File suffixes (Rojo): `.server.luau` = Script, `.client.luau` = LocalScript,
`.luau` = ModuleScript, `.model.json` = an instance such as a RemoteEvent.

## How systems are written

- A system is a module in `Services/` (server) or `Controllers/` (client) returning a table
  with optional `Init()` and `Start()`. `Main.server.luau` / `Main.client.luau` load them
  automatically: all `Init` run first (setup, no yielding), then each `Start` in its own thread.
  Do not add more `.server.luau` / `.client.luau` scripts; add a module instead.
  The one exception is `src/first/LoadingScreen.client.luau`: ReplicatedFirst code must be
  its own script, so it can't be a module loaded by `Main.client.luau`.
- See `TableService.luau` (server) and `MatchController.luau` (client) for the pattern.
- Tuning numbers (prices, speeds, cooldowns) go in `src/shared/Config.luau`.
- Start every file with `--!strict` and type function parameters.
- Use `game:GetService(...)`, `task.wait` / `task.spawn` / `task.delay` (never `wait`, `spawn`, `delay`).

## Remotes (client ↔ server)

- One file per remote in `src/remotes/`, e.g. `BuyItem.model.json`:
  `{ "className": "RemoteEvent" }` (or `"RemoteFunction"`). Name it after the action, PascalCase.
- Access with `ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuyItem")`.
- `Notify.model.json` is an unused example; delete it once real remotes exist.

## Security (most important)

- Never trust the client. The server decides money, damage, purchases, inventory and
  rewards. Clients only send requests ("I want to buy X"), and the server checks
  everything (can afford? in range? cooldown over? valid item id?).
- Validate every argument a RemoteEvent receives: type, range, and that it exists.
- Rate-limit remotes that a player could spam.

## Data saving

- Any DataStore change must handle errors (`pcall`), retry, save on `PlayerRemoving` and
  `game:BindToClose`, and never overwrite good data with defaults after a failed load.
- Say clearly in the PR when a change touches saving, so it gets tested on a test place first.

## Things to avoid

- Don't edit scripts directly in Studio: Rojo overwrites them. Edit files in this repo.
- Don't create or move parts in `Workspace` from code unless the feature needs it at runtime.
- Keep changes focused on the one feature in the task; don't reformat or rename unrelated files.
- Code must pass `selene src` and `stylua --check src` (CI runs both).
