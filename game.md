# The game

Reference for everyone (people and AI agents) working on this project: what we are
building and why. Coding rules are in `CLAUDE.md`. When this file and a task disagree,
ask the team rather than guessing, and update this file once something is decided.

**Name:** not decided yet ("anime-card-game" is only the repo name).

## In one sentence

A multiplayer Roblox card game where players bid on anime character cards in an auction,
place each card they won into a stat category, then battle: the strongest deck wins.

## The match (core loop)

The match starts with a universe vote, then goes through auction, fighter building and battle.

### 0. Universe vote

- Before the match, the players at the table **vote for the universe** the cards come from:
  a single series (e.g. **One Piece**, **Demon Slayer**) or **Multiverse**, which uses every
  card from every series.
- A universe is a value of the cards' `anime` field, so every card of one series must use
  exactly the same `anime` text.
- **Standalone options**, in menu order: Attack on Titan, Demon Slayer, Jujutsu Kaisen,
  My Hero Academia, Hunter x Hunter, One Punch Man, One Piece, Tokyo Ghoul,
  Fullmetal Alchemist: Brotherhood, and Sword Art Online. The list is based on
  AniList popularity for the anime entries represented in the roster. Each of these
  series has ten characters.
- **Multiverse** is preselected and draws from the full roster of 143 characters.
  Its highlight is a default selection. The server counts explicit votes.
- Universe tiles use title artwork from [Wikimedia Commons](https://commons.wikimedia.org/wiki/Category:Logos_of_anime_by_name),
  [Aniplex](https://aniplexusa.com/pdf/PR_030719_DemonSlayer_Premiere.pdf),
  [TOPpng](https://toppng.com/show_download/189587/qrirpls-boku-no-hero-academia-logo),
  [The Movie Database](https://www.themoviedb.org/tv/31911-fullmetal-alchemist-brotherhood/images/logos)
  and [SeekLogo](https://seeklogo.com/vector-logo/491187/sword-art-online). Multiverse
  uses its own badge. The client maps each universe ID to a tile on the Roblox
  image sheet. The tiles display artwork and vote status.
- Players have **15 seconds** to vote; the vote ends early once everyone has voted.
  Players can change their vote until then.
- **Most votes wins. A tie is broken at random** between the tied universes. **No votes
  at all means Multiverse.**
- During a match players can't jump (that would stand them up by accident; the phone
  jump button disappears). To leave, they tap **Quit** (top right) twice.
- **Quitting forfeits:** if a player quits or leaves the game during the match, the
  player who stayed **wins by forfeit** ("YOU WIN! <name> quit the match", with a Leave
  button; back to the Lobby after `Config.RematchSeconds`). No rewards exist yet; when wins
  start to count for something, a forfeit win counts like a normal win.

### 1. Auction: bid for cards

- The chosen pool is shuffled and offered one character at a time until both players have
  **five distinct characters** or every character in the pool has been offered.
- Players are shown cards, each with an anime character on it. While bidding, players see
  each card's **tier (S/A/B/C) but not its stats**. The stats stay hidden through placement and are intended to be revealed
  during battle.
- Every player starts the match with the **same budget: $250M**. (In code all money is
  counted in millions: `250` = $250M.)
- Cards are auctioned **one at a time**. Bidding on a card lasts **10 seconds**, and the
  bids are open: everyone sees the current bid and who made it.
- A bid **raises** the current highest bid by **$1M, $5M, $10M, $25M or $50M** (the
  first bid on a card is just the amount). Every bid **adds 1 second** to the timer
  (e.g. at 5s left, a bid puts it back to 6s).
- A player can **pass** on a card they don't want; passing is final for that card. You
  can't raise your own winning bid, and the highest bidder can't pass.
- The card is sold when the timer runs out, or **right away once every other player has
  passed** (a player who can't afford the smallest raise counts as passed). If both
  players pass with no bid, the unsold card is set aside and the next one comes up.
- The **highest bid wins the card** and that amount is taken from the winner's budget.
  A player stops bidding at five cards. Bids must leave **$1M for each slot that
  would still be empty after the purchase**.
- After every character in the pool has been offered, any empty team slots are filled
  from the shuffled unsold cards at **$1M each**. A character can only go to one team.
- The auction HUD puts the current lot and timer at the top and the raise buttons
  and Pass control at the bottom. Each raise button shows its resulting bid total.
- Both players can see their five team slots and the opponent's. As each card is sold
  or assigned, its portrait and name fill a slot. Wide screens show the teams on
  opposite sides. On short screens, **Cards Won** opens both teams. The auction
  summary shows both rosters and remaining budgets.

### 2. Placement: build your fighter

- Each player puts their 5 cards into the 5 **categories**, **exactly one card per
  category**: **strength, speed, durability, ability, IQ** (the same names as the card
  stats; the list is `src/shared/Categories.luau`).
- Both players reveal their purchased cards in auction order, one each at a time.
  The current portraits appear side by side, with the assigned cards in the attribute
  slots beside them.
- Players have **15 seconds per reveal** to tap one open attribute. This locks the
  assignment. When both players choose, the next pair is revealed after a short pause.
- On timeout, the active card is assigned to a random open attribute.
- Stats stay hidden during building. A card contributes only the stat for the
  attribute it was assigned to.

### 3. Battle

- **Showdown:** each player has a column with their Roblox avatar and name, the five
  attribute rows (icon, assigned card, hidden value) and an **AVG SCORE**.
- The players clash once per attribute. Each clash reveals both values, colours the
  winning row green and the losing row pink, and the AVG SCORE updates to the average of
  the stats revealed so far.
- The higher average across all five attributes wins. Equal averages result in a draw.
  The loser's column drops out.
- **Winner screen:** the winner's avatar with a crown, a **grade** for the build (S/A/B/C
  from the average, thresholds in `Config.GradeMinAverages`; display only), the five
  cards and stats, and a radar chart of the build. On a draw it shows your own build.
- **Rematch / Leave:** for `Config.RematchSeconds` (30 s) players can press **Rematch**;
  when both do, a new match starts at the same table. **Leave**, or the timer running
  out, stands the player up and returns them to the Lobby. If one player leaves, the other
  keeps the result screen with Rematch disabled.

## Screen orientation

The game is **landscape only** (`StarterGui.ScreenOrientation = LandscapeSensor`, set in
Studio): the match screens don't fit an upright phone.

## The Lobby

- A lobby with card-draft tables.
- A player sits at a table to wait for opponent(s); when the table is full, the match
  starts for the players seated there.
- How tables are built (in Studio, `Workspace.Lobby["Card Tables"]`): each table is a
  Model tagged **`GameTable`** containing one invisible **`Seat`** part per chair (`Seat1`,
  `Seat2`), placed on the chair and facing the table. `TableService` finds tables by the
  tag, puts a "Sit & Play" prompt on each free seat and knows who is seated where. A new
  table only needs the tag and its Seats: no code change.

## First release (scope)

Only this, from start to finish:

- Walk around the lobby, sit at a table, get matched with **one** opponent.
- Play a full **1v1** match: universe vote, auction, placement, battle, winner shown.
- Return to the Lobby afterwards.

## Lobby and progression

- The HUD opens the card index, player profile, reward claims, quests, title locker,
  chair locker and the Shop. Rankings, the community vote and feedback have no HUD buttons:
  players use their stands on the map. There is no spectate page and no lobby confetti
  button (dropped 2026-12-09); people walking by a table see its progress on the table's
  sign. The index exposes portraits, names, series and tiers. Base stats remain on the server.
- Players earn **cash** from completed matches and quests. Cash is separate from the
  auction budget. Friends in the same server increase match cash rewards.
- The **Shop** is one popup (pink header, one scrolling list) with five sections:
  **Bundles** (Starter Kit, Color Clash, VIP Pass: rows of their real contents from
  `LobbyCatalog.Offers`), **Chair Skins** (2-column cards with a turning 3D chair;
  cash-priced chairs are always available, and owned chairs show EQUIP / EQUIPPED), **Boosts** (one-win 2×
  cash / wins / streak), **Match Tools** (the Robux Match Tool Credit) and **Cash Packs**
  (Robux packs from `LobbyCatalog.CashPacks`, each shown once its developer product ID is
  set in `MatchTools.CashPackProductIds`, granted once per purchase by CheckoutService).
  Cash items go through the server's `Buy` action. The Shop tile and the wallet + open it
  at the top, and a rail offer opens it on that offer. Equipped chair colors are temporary art.
- The **Skins** tile opens **CHAIR SKINS**, the player's chair locker: only the chairs
  they own (the free classic chair included), each turning in 3D, equipped one first, in
  a 3-column grid with "Unlocked: X/Y" under it. The only action is EQUIP, through the
  server's equip-only `Equip` action (ownership checked, never spends cash). There are no
  prices or purchases there; new chairs come from the Shop, bundles and rewards. The
  Skins tile badge counts chairs gained this session that the player hasn't seen there yet.
- The **Titles** tile opens **TITLES**, a cyan-header locker with a green scrolling wins
  ladder. It opens near the equipped title and updates rows in place when progress changes.
  The badge counts unlocked titles other than the one equipped. The server confirms equip
  requests and updates the Profile and the overhead title. Reduced effects disables popup,
  button and row motion, title shimmer and unlock sparkles.
  The ladder is Rookie (0), Contender (3), Spark Duelist (6), Champion (10), Prism Ace (16),
  Arena Legend (25), Bannerbreaker (40), Crestkeeper (60), Rift Tactician (85), Storm Marshal
  (115), Astra Vanguard (150), Eclipse Captain (200), Dawn Sovereign (275), and Arena
  Ascendant (400). The bundle-only VIP title follows the ladder and unlocks through VIP Pass.
  Prism Ace (19 Robux), Rift Tactician (39), and Eclipse Captain (79) can also unlock early
  through the developer products in `MatchTools.TitleProductIds`. CheckoutService saves
  ownership and equips the title in the same profile write that records its purchase ID.
  Older saves default to empty title purchases and retain their equipped title.
- The right rail's **Index** opens the card collection: a blue INDEX popup with the
  collected total, tier tabs (ALL, then COMMON → LEGENDARY), a portrait grid (5 columns,
  4 on phones) and a detail panel with the selected card's tier frame (animated for EPIC
  and LEGENDARY), set reward and progress. Uncollected cards are dark with a padlock;
  collected ones show their portrait and N/T, and complete ones get a check and a glow.
  The detail hint cycles between the card's universe, "win it in an auction", "N more to
  go" and "SET COMPLETE". Winning a card in an auction collects one copy after a
  completed match. Practice and forfeits award no copies. Counts are saved in `p.cards`, capped at the
  tier target, and reaching the target pays that card's set reward once, recorded in
  `p.cardRewards`, with a "Set complete" toast. Targets and cash per tier live in
  `LobbyCatalog.CardTiers` (C 10 → $500, B 15 → $1,000, A 20 → $5,000, S 20 → $10,000).
  ALL sorts highest tier first, then by series and card name. Each tier tab sorts by series
  and card name. The popup reopens on ALL. The Index tile badge counts sets completed
  since the player last opened it this session.
  Stats are never sent to the client.
- The right rail's **Profile** opens a fixed player card beside the **PROFILE**,
  **BEST 3**, and **COLLECTION** pages. The player card shows the equipped
  title, progress toward the next wins title, and the month and year the save was
  created. Existing saves use their DataStore key creation time when available.
  New saves use their first successful load. Best 3 keeps distinct completed PvP
  builds ranked by average, using only the five values revealed for that player's
  fighter. Rating shows the grade of the best build using the winner screen thresholds.
  Practice, Tower, and forfeits do not add builds. Collection shares its per-tier
  counts with Index. The quest total counts saved claims from the update onward and
  includes claims still present in an older save when it is migrated. The lobby's
  friends boost and the waiting-table Invite control remain available.
- The FREE tile and the Daily Rewards pill open a rewards popup with three tabs, all
  granted by the server. **DAILY**: a 7-day streak track (one chair-skin day, or double
  cash if owned), resetting at midnight UTC. **GROUP**: $250 once per account for
  members of `Config.GroupId` (Roblox can't tell a game who liked it, so LIKE is only a
  reminder); "Coming soon" while no group is set. **PLAYTIME**: six tiers unlocked by
  today's (UTC) playtime (`LobbyCatalog.Settings.playtimeTiers`: 5 min $40 … 2 h $300 +
  a chair), each claimed once a day; it replaces the old one-shot session gift. FREE
  opens the first tab with something to claim (Playtime → Group → Daily), else the last
  tab used; the pill always opens Daily. Robux Skip Day / Claim All / Skip All are built
  (granted once per purchase through CheckoutService) but hidden until
  `Config.RewardProductsEnabled` and their product IDs are set. Community votes are
  counted per live server with one vote per player per week.
  At the mailbox, **Write feedback** opens Roblox’s written feedback form directly.
  Written responses go to Creator Dashboard → Audience → Feedback.
- Profiles and the top cash, wins, streak, playtime and tower-floor rankings persist
  in live servers. Studio uses isolated in-memory profiles; persistence requires a
  separate published test place to verify.
- **Lobby layout** (zones, so new players read the room at a glance; no floor signs):
  - **Entrance (south):** the spawn sits in the Entry Court facing the gateway, with an
    open walkway into the hall.
  - **Play (centre):** the six card tables in a 3 × 2 grid on the indigo rug.
  - **Shopping (west):** the Shop stand and the chair gallery
    (a row of turning chairs along the west wall).
  - **Rewards & challenges (east):** the Free Gift stand and the Battle Tower portal.
  - **Community (rear wall):** the Challenger Vote station (built 1.4× size,
    `Config.VoteStationScale`), the leaderboard monuments
    with their #1 podiums, the Ranks prompt in front of them and the feedback mailbox.
  - Walkways are at least 10 studs wide, with at least 6 studs of clear floor in front of
    every stand, board and prompt.
- Runtime lobby signs mark the shops, rewards, vote, feedback and leaderboard stands.
  Everything built by code takes its position from a Studio part, so the layout is
  changed in Studio without code (the code's numbers are only a fallback):
  - `Lobby Art/Concourse Stations/<Shop|Free>/PromptAnchor` (with their Studio models),
    `Concourse Stations/Vote` (the model's pivot) for the vote station;
  - `Lobby Art/Stand Anchors/Feedback` for the mailbox (stands with no Studio model);
  - `Lobby Art/Showroom/ShowroomAnchor` for the chair gallery (its facing sets the row);
  - `Lobby Art/Rankings/RowAnchor` (first board; the row runs toward +X) and
    `Rankings/PromptAnchor` (the Ranks prompt).
  An optional `ArenaLobbyAnchor` part still shifts the fallback positions together.
  Nearby spectators see public match progress and acquired or assigned portraits only.
- **Duel** is 1v1. **Practice** adds an auction bot and pays no progression rewards.
  **Party** is four-player
  free-for-all scored by final average; the showdown compares each viewer with their
  strongest rival. Four-player tables offer only pools with at least 20 cards.
- While waiting, the first seated player can change the table mode, invite friends,
  leave, or start a solo match at a two-seat table. Table 02 gets temporary extra seats for four-player Party. The other default tables are two-seat tables.
- One Robux Tool Credit buys one use of a match advantage. Swipe exchanges your latest
  acquired card for the other side's highest-tier eligible card. Trade exchanges the
  latest eligible lots. Build tools reveal the active card's stats or best free slot,
  cycle or reverse your remaining order, or exchange two unassigned active cards.
  Each advantage can be used once per match. Cosmetic effects and tier-count odds
  are free. Paid order controls have predictable outcomes.
- Tool Credits carry over between sessions. Roblox receipts grant credits on the server
  and duplicate receipts are ignored. If a round moves on before a paid tool can
  apply, the wallet gives the credit back. Checkout uses the repeatable developer
  product configured in MatchTools.luau. A zero ID disables checkout.
- The Challenger Vote station (red gate, gold board, two portrait pads) shows the two
  configured candidates with this server's weekly tally. Players vote by using a pad's
  prompt; the first pick each session shows a small Like & Vote reminder (Cast Vote /
  Back). Only the voter sees their YOUR VOTE marker, after the server confirms. A side
  sign suggests giving the experience a thumbs-up on its Roblox page; the vote does not
  depend on platform likes.

## Battle Tower

- Use the **Battle Tower** portal in the Lobby. The portal model in Team Create is tagged
  `TowerPortal`. Its PrimaryPart holds the prompt and the optional `View` part sets the
  preview camera. Tower is a separate solo challenge.
- The portal shows the next floor, its boss and a progress rail with milestones at
  10, 25, 50, 75 and 100. The boss uses one roster card for all five stats. Bosses are
  distinct and ordered by increasing total stats. The boss's values and average are
  public in Tower.
- After the ready countdown, the server rolls five distinct cards. Assign each to a
  free stat within 20 seconds. A timeout uses a random free stat. Each floor has
  three rerolls from the unused pool. Rerolling keeps the current timer running. The
  player's numbers stay hidden until the showdown.
- Beat the boss's average to clear the floor. A tie or loss stays on the same floor
  with a free retry. Clears pay $100 on floor one and $10 more per floor. Floor 100
  ends with **Tower Complete**. Leaving retains saved progress.
- A 9-Robux developer product grants one saved skip. Redeem it at the portal to move
  up one floor and collect that floor's full cash reward. The final boss must be
  defeated. The server saves the skip redemption, advancement and reward together
  and deduplicates purchase receipts. Checkout and persistent saves require a private
  published test before release.

## Rules for building it

- **The server runs the match.** It owns the votes, the random card draw, the budgets,
  the bids, which cards each player won, the assignments, the reveal timers and the
  battle result. Clients only send requests ("I vote Naruto", "I bid 50", "put card X in
  speed") and display what the server tells them. Validate every request: is the universe
  one of the options, is it this player's turn, can they afford the bid, is the card
  theirs, is the timer still running, is the category valid.
- **Randomness happens on the server** (use `Random.new()` there). The client never picks
  or sees cards before the server reveals them.
- **Hidden stats stay on the server.** Anything in `ReplicatedStorage` can be read by
  every client (and exploiters), so the card data lives server-side and the server sends
  clients a public version of a card (`Cards.ToPublic`: id, name, anime, image,
  imageRect when present, and tier) until the game reveals its stats.
- **Timers live on the server.** The client may show a countdown, but the server decides
  when a phase ends.
- Each table runs its own match independently; a server will host several tables at once.
- If a player leaves mid-match, the server must end or resolve the match cleanly (see
  open questions).
- Match tuning (budget, timers, team size, bid increments, auto-fill price and tier
  thresholds) lives in `src/shared/Config.luau`. Character stats live in
  `src/server/Data/Characters.json`.

## Look & feel

Target: the bright, loud, chunky look of popular Roblox simulator games: thick outlines,
big bold text, glossy 3D icons, lots of pop-in animation. **Our own version of it:**
use our palette, icons, wording and layouts below. Don't copy another game's screens,
button names, icons or leaderboard/bundle designs, even when using one as reference.

Decided 2026-12-07 (from reference screenshots): restyle what exists first (match
screens + a basic HUD); shop, skins, leaderboards etc. are later features, built
directly in this style.

The expanded lobby in Team Create has a dedicated ranking promenade, a chair
showroom, and a separate alcove for the Prism Gate. The showroom shares six
original anime-inspired chairs with the Skins shop. Their source is
`assets/ui/lobby-chairs.blend`, and `src/shared/ChairBlueprints.json` holds
the Roblox preview and equipped-chair geometry. The chair names are cosmetic,
so existing ownership and prices still use the same IDs.
The chair showcase adds nine original skins with animated accents on select models from `assets/ui/showcase-chairs.blend`.
The static **SKINS** sign marks the showcase. The chairs float with their cushions
about 4.5 studs above the lobby floor. Walk up to a chair to buy it at
its catalog price or equip it if owned. Cash-priced chairs can be bought at any
time from the showcase or Shop. Bundle and reward unlocks keep their existing rules.
The leaderboards display live cash, wins, streak, playtime and Tower progress.
Each is a slate monument (built by `LeaderboardService`, replacing the Studio
kiosks at runtime) with medal rows for the top three, headshots, and a list that
scrolls past the visible rows. A podium to the right of each board shows the #1
player's Roblox avatar with their @username, or a placeholder if it can't load.
The concourse has displays for the Bundle Boutique, Playtime Gift
and Challenger Vote, each using its existing interaction prompt.

The lobby uses color-coded panels, illustrated offer and reward cards, and an
Index with tier tabs and portraits sorted by anime series. On compact screens the auction puts Quit and
Lot Tools above the lot header, and the build keeps its tool entry above the
attribute rows. Opening match tools briefly dims the match behind the tray.

### Colours

| Use | Colour | Hex |
|---|---|---|
| Primary (main buttons, headers, our side) | electric blue | `#1F6BFF` (light `#4FA3FF`) |
| Accent (money, wins, highlights, call to action) | yellow | `#FFD21F` (dark `#F2A900`) |
| Outlines and text strokes | deep navy | `#0B1640` |
| Confirm / bid / positive | green | `#3DDC4A` |
| Danger / pass / leave / opponent | red | `#FF3B3B` |
| Secondary / rare | purple | `#8B5CF6` |
| Text | white (always with a navy outline) | `#FFFFFF` |

Tier colours stay: S gold, A purple, B blue, C grey.

### Text
- Titles and numbers: `Enum.Font.FredokaOne`, white, thick navy outline (`UIStroke`
  3–4 px, Contextual). Big: titles and key numbers (bids, timers, scores) are the
  largest things on screen.
- Small labels: `Enum.Font.GothamBlack`, still outlined.
- Short, punchy wording in our own words ("YOUR TURN!", "SOLD!", "YOU WIN!").

### Buttons
- Rounded corners (~12 px), navy outline 3 px, vertical gradient (lighter top).
- Colour by meaning: yellow = main action, green = confirm/bid, red = pass/leave/quit,
  blue = neutral/info, purple = special.
- Feel: grow slightly on hover, squash on press (scale ~0.94), pop in with a bounce.
- Big touch targets: at least 44 px tall on the smallest phone.
- HUD menu buttons (later): square tiles with a 3D icon and an outlined label, a red
  round badge for counts.

### Match screens
- No panel behind the screen: the 3D world stays visible, blurred (`BlurEffect` in
  Lighting while a match screen is open) and slightly darkened.
- Layout: title + timer at the top, the cards / VS in the middle, action buttons in a
  row along the bottom.
- Each player has a side colour: **you = blue, opponent = red**.

### Icons and art
- Glossy, chunky 3D icons rendered in Blender (`assets/ui/`), saturated colours, strong
  highlights, navy outline. Packed into image sheets (`Art.luau`).
- Card portraits keep their tier-coloured frame; S cards may get an animated glow.

### Motion
- Things pop in (Back/Bounce easing), numbers count up, wins get confetti and a crown.
- Keep animations short (≤ 0.5 s) so they never slow the game down.
- The match has original cues for accepted bids, sales, assignments, clashes and wins.
  The speaker button next to Roblox's top-bar controls toggles game audio in the
  lobby and during matches. Sound starts On each session. The source audio is in
  `assets/ui/audio`.

## Characters and art

The cards use characters from **existing anime series**.

All cards live in **`src/server/Data/Characters.json`**: server only, so players can't read
the stats (Rojo turns it into the ModuleScript `ServerScriptService.Server.Data.Characters`,
which returns the list as a table). Use it through `src/server/Data/Cards.luau` (tiers,
random draws, public card info). Each entry:

```jsonc
{
  "id": "db-01",            // unique, never reuse or rename: saved data may point to it
  "name": "Goku",
  "anime": "Dragon Ball Z / Super",
  "image": "rbxassetid://78294095386785",
  "imageRect": { "x": 2, "y": 2, "size": 224 },
  "stats": { "strength": 96, "speed": 92, "durability": 70, "ability": 40, "iq": 30 }
}
```

Balance rules for stats (keep them when adding or editing characters):

- Each stat is **20–100**. Every character has one or two standout stats and at least
  one clear weakness (50 or below), so where a card is placed matters.
- The total of strength, speed, durability, and ability sets the tier: **S ≥ 285, A ≥ 258, B ≥ 233, otherwise C**.
  IQ stays hidden and does not count toward the tier. The thresholds live in
  `Config.CardTierMinTotals`.
- No character is the best at everything, and some cheaper cards top a category
  (e.g. Levi and Killua for speed), so the auction stays a real choice.

The [Figma portrait gallery](https://www.figma.com/design/6HInjqKNp2KWavmNgjeGJw?node-id=11-2)
holds the individually exportable 224 × 224 character portraits. Roblox packs portraits
into image sheets. The `imageRect` field identifies the square to display on a sheet,
with `x` and `y` measured in pixels from its top-left corner. For an individual Roblox
image, omit `imageRect`. Use `CardView.CreatePortrait` to render either format.

**UI art** (VS badge, stat icons, crown, trophy, S/A/B/C tier badges) is rendered in
Blender in a bright, chunky, toy-like style: source `assets/ui/ui-art.blend`, packed into
`assets/ui/ui-sheet.png` and uploaded to Roblox as one image. `src/client/UI/Art.luau`
cuts the icons out of it; to change one, edit the .blend, re-render, re-pack, re-upload
and update the image ID there.

The match screens live in `src/client/UI/UniverseView.luau`,
`src/client/UI/AuctionView.luau`, `src/client/UI/PurchaseView.luau`,
`src/client/UI/PlacementView.luau`, and `src/client/UI/BattleView.luau`. The client
`MatchController` routes server updates to those views.

Risk to keep in mind: Roblox can remove games or assets for using copyrighted characters
and art without permission, after a complaint from the rights holder. Keep card data
(names, images, stats) in one place, so characters or art can be swapped quickly if needed.

## Open questions

Not decided yet. Do not invent answers in code: ask, then record the decision here.

- **Game name.**
- **Random draw:** purely random, or a fixed mix of tiers (e.g. at least one S card) so
  matches are not lopsided?
- **Auction:** does money left over matter after the auction?
- **Cards:** should the tier set a starting price in the auction?
- **Lobby:** how many tables? Can people watch a match at a table?
- **Rewards:** does winning give anything (coins, stats) that is saved between sessions?
