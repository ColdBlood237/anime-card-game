# anime-card-game

Scripts for our Roblox game. Code lives here and is synced into Studio with
[Rojo](https://rojo.space). The map and models are built in Studio with Team Create.

## Current build

Play a 1v1 from universe voting through the auction and five-category placement.
The vote offers ten standalone anime series and a preselected Multiverse. For match
rules, roster artwork, and what remains for battle, see [game.md](game.md).

## One-time setup (each person)

1. Install [Rokit](https://github.com/rojo-rbx/rokit) (the tool manager), then in this folder run:
   ```
   rokit install
   ```
   This installs the exact versions of Rojo, selene and StyLua listed in `rokit.toml`.
2. Install the Rojo plugin in Studio:
   ```
   rojo plugin install
   ```
3. Optional, for VS Code: the *Rojo*, *Luau Language Server*, *selene* and *StyLua* extensions.
4. Get invited to the game's Team Create, and to this repo on GitHub.

## Working on something

Everyone does a bit of everything, so the only rule is: **claim it before you start**.

1. **Claim** — open (or pick) a GitHub issue and assign yourself. If someone else is on
   the same system, talk first.
2. **Branch** — `git checkout main && git pull`, then `git checkout -b feature/shop`.
3. **Build it** — ask your AI to do the task. It reads `CLAUDE.md` for our rules.
4. **Test locally** — open your own copy of the place (in the Team Create game:
   File → Save to File, re-download when the map changes a lot). Run `rojo serve`,
   click *Connect* in the Rojo plugin, and press Play.
5. **Check** — `selene src` and `stylua src` (auto-formats).
6. **Pull request** — push and open a PR. Another person skims it and tests if it is risky
   (anything about money, purchases or saving). Merge when approved.
7. **Update the real game** — after merging, sync `main` into the Team Create place
   (`git pull`, `rojo serve`, Connect). Only ever sync `main` there, never a branch.

## Building in Studio

- Build the map and models in Team Create. The match UI is built in Luau in this repo.
- Rojo only manages the folders listed in `default.project.json`
  (`ReplicatedStorage.Shared`, `ReplicatedStorage.Remotes`, `ServerScriptService.Server`,
  `StarterPlayerScripts.Client`). Anything else, like `Workspace`, is safe from Rojo.
- **Don't edit scripts inside those folders in Studio**; the next sync overwrites them.

## Layout

```
src/
  server/            ServerScriptService.Server
    Main.server.luau   loads every module in Services/
    Services/          one module per server system
  client/            StarterPlayerScripts.Client
    Main.client.luau   loads every module in Controllers/
    Controllers/       one module per client system
  shared/            ReplicatedStorage.Shared (both sides)
  remotes/           ReplicatedStorage.Remotes (one .model.json per RemoteEvent)
```

See `CLAUDE.md` for coding rules.
