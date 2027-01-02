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
  a standalone pool or **Multiverse**, which uses every card from every series.
- **Standalone options**, in menu order are Attack on Titan, Demon Slayer, Jujutsu Kaisen,
  My Hero Academia, Hunter x Hunter, One Punch Man, One Piece, Dragon Ball, Naruto, Bleach,
  and JoJo's Bizarre Adventure.
- **Dragon Ball** pools the Dragon Ball anime titles in the roster. **Naruto** pools Naruto
  franchise titles, including Boruto if it is added to the roster. The current pools contain
  Dragon Ball Z / Super and Naruto Shippuden respectively. Cards keep their source anime labels.
  Tokyo Ghoul, Fullmetal Alchemist: Brotherhood, and Sword Art Online remain in Multiverse.
- **Multiverse** is preselected and draws from the full roster of 393 characters.
  Its highlight is a default selection. The server counts explicit votes.
- A standalone universe uses each card's `seriesStats` for both gameplay and rarity.
  Multiverse matches, Battle Tower, and the Index use the Multiverse `stats` profile.
- Universe tiles use title artwork from [Wikimedia Commons](https://commons.wikimedia.org/wiki/Category:Logos_of_anime_by_name),
  [Aniplex](https://aniplexusa.com/pdf/PR_030719_DemonSlayer_Premiere.pdf),
  [TOPpng](https://toppng.com/show_download/189587/qrirpls-boku-no-hero-academia-logo),
  [The Movie Database](https://www.themoviedb.org/tv/31911-fullmetal-alchemist-brotherhood/images/logos)
  and [SeekLogo](https://seeklogo.com/vector-logo/491187/sword-art-online). Multiverse
  uses its own badge. The client uses its Roblox image sheet and Creator Store wordmarks for
  [Dragon Ball](https://create.roblox.com/store/asset/84891464770777),
  [Naruto](https://create.roblox.com/store/asset/32488877), and
  [Bleach](https://create.roblox.com/store/asset/7453188091).
  JoJo uses the [English wordmark](https://commons.wikimedia.org/wiki/File:Jojo%27s_Bizarre_Adventure_(English_logo).png).
  A wide grid of dark, series-colored tiles places each logo over a soft
  light burst. A green outline marks your vote, and black tags show who picked each
  tile. The heading switches from **Choose the Universe** to your pick. Below the
  green timer, the footer names the players the match is waiting for.
- Players have **15 seconds** to vote; the vote ends early once everyone has voted.
  Players can change their vote until then.
- **Most votes wins. A tie is broken at random** between the tied universes. **No votes
  at all means Multiverse.**
- The winner stays visible while the other tiles fade. A shared three-second countdown
  starts, and the winner's logo pops into the center after 0.7 seconds. Ties and default
  wins get a short explanation. Reduced effects shows the reveal immediately. At the end,
  the screen cuts to the auction, whose header carries the universe name and logo.
- During a match players can't jump (that would stand them up by accident; the phone
  jump button disappears). Players can leave a match through the Roblox menu.
- **Quitting forfeits:** if a player quits or leaves the game during the match, the
  player who stayed **wins by forfeit** ("YOU WIN! <name> quit the match", with a Leave
  button; back to the Lobby after `Config.RematchSeconds`). No rewards exist yet; when wins
  start to count for something, a forfeit win counts like a normal win.

### 1. Auction: bid for cards

- The chosen pool is shuffled and offered one character at a time. The auction ends
  when every player has **five distinct characters**. The lot number advances only
  when a player receives a card.
- Each lot shows a large centered card with its portrait, series and rarity. Above it
  are the chosen universe and lot number. The current bid, leader and countdown sit
  below it. The team rails show each side's won cards. A sold card flies to the winner's
  visible slot, while an unsold or automatically assigned card fades. Reduced effects
  swaps the card without motion. Stats become public during battle, with a private
  Reveal All option during placement.
- Every player starts the match with the **same budget: $250M**. (In code all money is
  counted in millions: `250` = $250M.)
- Cards are auctioned **one at a time**. Bidding on a card lasts **10 seconds**, and the
  bids are open: everyone sees the current bid and who made it.
- A bid **raises** the current highest bid by **$1M, $5M, $10M, $25M or $50M** (the
  first bid on a card is just the amount). Every bid **adds 3 seconds** to the timer
  (e.g. at 5s left, a bid puts it back to 8s), but never above the initial 10 seconds
  (at 9s left, a bid puts it back to 10s).
- A player can **pass** on a card they don't want; passing is final for that card. You
  can't raise your own winning bid, and the highest bidder can't pass.
- The card is sold when the timer runs out, or **right away once every other player has
  passed** (a player who can't afford the smallest raise counts as passed). If the
  lot closes with no bids, the unsold card is set aside and the next one comes up
  under the same lot number.
- The **highest bid wins the card** and that amount is taken from the winner's budget.
  A player stops bidding at five cards. Bids must leave **$1M for each slot that
  would still be empty after the purchase**.
- Once only one player has empty slots, the next characters in the shuffled deck go
  to that player in order, with bidding and passing disabled.
- If the deck runs out, remaining slots are filled from the cards set aside earlier.
  Automatic assignments cost up to **$1M each** and are free once the player's
  balance reaches zero. A character can only go to one team.
- The auction HUD shows lime raise buttons with their resulting bid totals. The row
  beneath them holds **PASS**, rainbow **STEAL** (19 Robux), and blue **SWAP**
  (15 Robux). Each purchase is available once per match during an open lot.
- STEAL transfers a chosen rival fighter into your empty team slot. The rival keeps
  their original bid spent, gets a notice, and can bid again to fill their vacancy.
  STEAL is available only while the remaining deck can fill every team's vacancies.
  SWAP exchanges a chosen fighter from each team. Party lists each rival separately.
- Both actions use the same picker and Roblox checkout. Your bid controls pause while
  the picker is open, and the auction keeps running. Declining returns to confirmation.
  The participants see the transfer in their team rails unless reduced effects are on.
- Both players can see their five team slots and the opponent's. As each card is sold
  or assigned, its portrait and name fill a slot. Both teams stay visible on opposite
  sides throughout bidding. Short screens use compact portraits and names below
  each budget, with a team count and space for the Party rival selector.
- The six-second handoff celebrates the auction, then showcases your team below your
  first build rival, with spending, remaining budgets and rarity totals. The build
  banner sweeps in as the cards fly to the attribute columns. Reduced effects shows
  the same rosters in static rows and crossfades into the build screen. The first
  placement reveal starts on the server's normal schedule.

### 2. Placement: build your fighter

- Each player puts their 5 cards into the 5 **categories**, **exactly one card per
  category**: **strength, speed, durability, ability, IQ** (the same names as the card
  stats; the list is `src/shared/Categories.luau`).
- Players reveal their purchased cards in auction order. Each round opens with a
  four-second cosmetic portrait roll. The server then reveals the real cards and
  starts the shared **15-second** countdown. The HUD shows both avatars, current
  fighters and the five attribute slots on each side.
- Tap an open attribute to assign the active card. The portrait flies into the slot,
  and the next round starts after everyone places or the timer expires.
- On timeout, the active card is assigned to a random open attribute.
- **Reveal All (20 Robux)** privately shows the buyer the base stats of already
  revealed fighters for the rest of the build. Future fighters' stats stay hidden
  until those fighters are revealed. A card contributes only its assigned attribute.
- **Shuffle (40 Robux)** rearranges the displayed rival's filled slots once they
  have at least two. Empty slots stay open and the rival receives a notice.
  Each action is available once per match. A saved free retry of that action pays for it
  instead of Robux (see below).

### 3. Battle

- After both builds lock, the filled lineup holds over the blurred table.
  Reveal All and Shuffle close when the builds lock.
- **Showdown** opens with a five-second server countdown. The avatar columns collide on
  **FIGHT!**, then Strength, Speed, Ability, IQ and Durability clash in order, one pair
  every 0.93 seconds. At each impact the cards meet at the center seam, a gold burst
  flashes, and the defeated row spins up and out. Each side adds the revealed value
  divided by five to its **AVG SCORE**. Gold marks the leader. Ties and reduced effects
  keep both rows visible.
- The server's higher five-stat average wins. Equal totals produce a draw.
  The losing column drops and the winner moves to the center.
- **Results** show each assigned fighter and stat, the avatar, the existing S/A/B/C
  grade and a five-axis radar. **Flip** switches between winner and runner-up,
  or between the two builds on a draw. Only the winner wears the crown.
- **Rematch** shows votes and the remaining time. All human participants must vote to
  rematch. **Leave** or the 30-second timeout frees the seat and returns the player
  to the Lobby. Tower retains its floor-specific result actions.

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
  table only needs the tag and its Seats: no code change. At an occupied seat the
  player's equipped chair skin replaces the full wooden chair. Animated decorations
  keep moving while the seat stays in place. The wooden chair
  returns when they stand up or equip Classic.

## First release (scope)

Only this, from start to finish:

- Walk around the lobby, sit at a table, get matched with **one** opponent.
- Play a full **1v1** match: universe vote, auction, placement, battle, winner shown.
- Return to the Lobby afterwards.

## Lobby and progression

- On touch screens, the lobby uses compact side rails, right-aligned Daily Rewards
  and Quests pills, and a two-row wallet. The Friends Boost plus opens Invite.
  The HUD uses Roblox's safe insets and fits around the native movement and jump controls.

- The HUD opens the card index, player profile, reward claims, quests, title locker,
  chair locker and the Shop. Rankings, the community vote and feedback have no HUD buttons:
  players read the leaderboard monuments and use the vote and feedback stands on the map. There is no spectate page and no lobby confetti
  button (dropped 2026-12-09). Each table has a floating board for nearby spectators.
  During solo AI and PvP builds, it shows the players, the current turn and the cards
  already assigned to each attribute. Unplaced cards and base stats stay private.
  During the fight, the board keeps both completed builds above a brawl cloud with
  comic impacts and quiet punches heard only nearby. Results show the winner or draw.
  Solo AI and PvP auctions show the floating lot card, current bid, flame countdown,
  and each seat's remaining budget and cards won. Vote and Party use the match
  status line. Idle tables show seats and the
  win reward where applicable. Players in the match use their own match screen.
  The index exposes portraits, names, series and rarities. Base stats remain on the server.
- Players earn **cash** from completed matches and quests. Cash is separate from the
  auction budget. Friends in the same server increase match cash rewards.
- The **Shop** is one popup (pink header, one scrolling list) with four sections:
  **Bundles** (Starter Kit: Cloudcrest for $950; Color Clash: Cinder Jet and
  Prism Runner for $3,150; VIP Bundle: Sunforge and the VIP title for 99 Robux).
  Existing bundle owners receive the new chairs and keep their original items.
  **Chair Skins** shows turning 3D previews for the showroom lineup. Ferncraft
  costs $600, attainable after five $75 wins from the $250 starting wallet before
  bonuses. Visual complexity and animation raise cash prices up to $2,400 for
  Prism Runner. Frost & Flame costs 30 Robux. Owned chairs show EQUIP / EQUIPPED.
  Other sections include **Boosts** (one-win 2×
  cash / wins / streak, sold for **6 Robux each**), and **Cash Packs**
  (Robux packs from `LobbyCatalog.CashPacks`, each shown once its developer product ID is
  set in `MatchTools.CashPackProductIds`, granted once per purchase by CheckoutService).
  Cash items go through the server's `Buy` action. The Shop tile and the wallet + open it
  at the top, and a rail offer opens it on that offer.
- The **Skins** tile opens **CHAIR SKINS**, the player's chair locker: only the chairs
  they own (the free classic chair included), each turning in 3D, equipped one first, in
  a 3-column grid with "Unlocked: X/Y" under it. The only action is EQUIP, through the
  server's equip-only `Equip` action (ownership checked, never spends cash). There are no
  prices or purchases there; new chairs come from the Shop, bundles and rewards. The
  Skins tile badge counts chairs gained this session that the player hasn't seen there yet.
  On short screens (phones in landscape) the unlocked counter moves into a slim header
  and each row fits as many smaller cards as the width allows.
- The **Titles** tile opens **TITLES**, a cyan-header locker with a green scrolling wins
  ladder. It opens near the equipped title and updates rows in place when progress changes.
  The badge counts unlocked titles other than the one equipped. The server confirms equip
  requests and updates the Profile and the overhead title. Reduced effects disables popup,
  button and row motion, title shimmer and unlock sparkles.
  The ladder is Rookie (0), Contender (3), Spark Duelist (6), Champion (10), Prism Ace (16),
  Arena Legend (25), Bannerbreaker (40), Crestkeeper (60), Rift Tactician (85), Storm Marshal
  (115), Astra Vanguard (150), Eclipse Captain (200), Dawn Sovereign (275), and Arena
  Ascendant (400). The bundle-only VIP title follows the ladder and unlocks through VIP Bundle.
  Prism Ace (19 Robux), Rift Tactician (39), and Eclipse Captain (79) can also unlock early
  through the developer products in `MatchTools.TitleProductIds`. CheckoutService saves
  ownership and equips the title in the same profile write that records its purchase ID.
  Older saves default to empty title purchases and retain their equipped title.
- The right rail's **Index** opens the card collection: a blue INDEX popup with the
  collected total, rarity tabs (ALL, then COMMON → LEGENDARY), a card grid (5 columns,
  4 on phones) and a detail panel with the selected rarity card, set reward and progress.
  Uncollected cards are dark with a padlock;
  collected ones show their portrait and N/T, and complete ones get a check and a glow.
  The detail hint cycles between the card's universe, "win it in an auction", "N more to
  go" and "SET COMPLETE". Winning a card in an auction collects one copy after a
  completed match. Solo AI matches and forfeits award no copies. Earned counts in `p.cards`
  survive rarity changes, including copies above a card’s new target. New copies
  accumulate up to the current target. The set reward pays once per card ID, with a
  "Set complete" toast. An already paid set stays complete in the Index through
  `p.cardRewards`. An unpaid set that already meets its new target pays on the next
  eligible acquisition. Targets and cash per rarity live in
  `LobbyCatalog.CardRarities` (Common 10 → $500, Rare 15 → $1,000, Epic 20 → $5,000,
  Legendary 20 → $10,000). ALL sorts highest rarity first, then by series and card name.
  Each rarity tab sorts by series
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
  Solo AI, Tower, and forfeits do not add builds. Collection shares its per-rarity
  counts with Index. The quest total counts saved claims from the update onward and
  includes claims still present in an older save when it is migrated. The lobby's
  friends boost and the waiting-table Invite control remain available.
- The FREE tile and the Daily Rewards pill open a rewards popup with three tabs, all
  granted by the server. **DAILY**: a 7-day streak track that awards Ferncraft on
  day four, or double that day's cash if already owned. It resets at midnight UTC. **GROUP**: $250 once per account for
  members of `Config.GroupId` (Roblox can't tell a game who liked it, so LIKE is only a
  reminder); "Coming soon" while no group is set. **PLAYTIME**: six tiers unlocked by
  today's (UTC) playtime (`LobbyCatalog.Settings.playtimeTiers`: 5 min $40 … 2 h $300
  plus Glacier Bastion, or $500 if already owned), each claimed once a day; it replaces the old one-shot session gift. FREE
  opens the first tab with something to claim (Playtime → Group → Daily), else the last
  tab used; the pill always opens Daily. Robux Skip Day (25), Claim All (45) and Skip All
  (49) are on sale (`Config.RewardProductsEnabled`), granted once per purchase through
  CheckoutService. Community votes are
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
    with their #1 podiums (look-only: no prompt to open them) and the feedback mailbox.
  - Walkways are at least 10 studs wide, with at least 6 studs of clear floor in front of
    every stand, board and prompt.
- Runtime lobby signs mark the shops, rewards, vote and feedback stands.
  Everything built by code takes its position from a Studio part, so the layout is
  changed in Studio without code (the code's numbers are only a fallback):
  - `Lobby Art/Concourse Stations/<Shop|Free>/PromptAnchor` (with their Studio models),
    `Concourse Stations/Vote` (the model's pivot) for the vote station;
  - `Lobby Art/Stand Anchors/Feedback` for the mailbox (stands with no Studio model);
  - `Lobby Art/Showroom/ShowroomAnchor` for the chair gallery (its facing sets the row);
  - `Lobby Art/Rankings/RowAnchor` (first board; the row runs toward +X).
  An optional `ArenaLobbyAnchor` part still shifts the fallback positions together.
  Nearby spectators see public match progress and acquired or assigned portraits only.
- **Duel** is 1v1 and pays a base $75 per win. **Party** is a four-player
  free-for-all scored by final average; the showdown compares each viewer with their
  strongest rival. Four-player tables offer only pools with at least 20 cards.
- While waiting, a seated player can invite friends, leave, or select **Play With AI**
  from a two-seat table. Solo AI matches reserve the other seat for the Practice Bot.
  A win pays $25 and gives no PvP progression. All current Lobby tables seat two
  and start a duel when both seats are occupied by players.
- The Practice Bot has seven per-player levels based only on completed wins against it.
  Levels unlock at 0, 1, 3, 5, 8, 12 and 17 bot wins, never go down, and each win's
  reward notice shows the current level or a level-up. New and existing players start
  at level 1. Level 7 uses the previous expert settings; earlier levels misjudge card
  stats and sometimes place a card in a random free stat. Bot losses, ties and
  abandoned matches do not advance the level.

### Tutorial

- On a new player's first join, the client waits for the loading screen and character,
  then the server finds a free two-seat table and starts a guided Multiverse match
  against the Practice Bot. If every table is occupied, the player sees a waiting
  message with SKIP and the server retries every three seconds.
- The lesson pauses for the universe introduction, first bid, sold card, outbid,
  pass, rarity explanation, first two build picks and showdown introduction. Later
  lots and build picks are free play. The bot takes weak cards and arranges its hand
  for its lowest total; unsold strong cards fill the player's team.
- The free lots end as soon as their result is settled, so the auction takes about
  30–40 seconds after the last tip. A lot the player leads sells after one second; a
  weak card the bot leads sells two seconds after its bid unless the player outbids or
  passes. If nobody bids on a strong card, a hint points at +$10M after four seconds
  (without pausing), and when the timer ends it goes to the player as an automatic fill
  for $1M. SOLD pauses 1.2 s, and once the player has five cards the bot gets its last
  cards half a second apart. The counter reads LOT x/10, counting sold cards. These
  timings are tutorial-only (`Config.Tutorial*`); other auctions are unchanged.
- Completing the lesson pays $250 once and saves `tutorial = "done"`. SKIP pays
  nothing and saves `"skipped"`; leaving halfway leaves `"new"` for the next join.
  Tutorial matches do not give Practice or PvP progress. HOW TO PLAY beside PLAY
  WITH AI at a two-seat table replays the lesson without changing progress or cash.
- SWAP, STEAL, REVEAL ALL and SHUFFLE share one pending checkout. The server records
  receipts in the saved MatchToolWalletV1 wallet and ignores duplicates. If the action
  becomes invalid before it can apply, the buyer keeps one **free retry of that same
  action**: the next time they use it, the free retry is spent instead of opening the
  Robux prompt, and its button shows FREE. Free retries carry over between sessions.
  (There are no Tool Credits; the Match Tool Credit product is off sale.)
- The Challenger Vote station (red gate, gold board, two portrait pads) shows the two
  configured candidates with this server's weekly tally. Voting is temporarily paused,
  with a Coming Soon sign in front of the pads. When enabled, players vote by using a pad's
  prompt; the first pick each session shows a small Like & Vote reminder (Cast Vote /
  Back). Only the voter sees their YOUR VOTE marker, after the server confirms. A side
  sign suggests giving the experience a thumbs-up on its Roblox page; the vote does not
  depend on platform likes.

## Battle Tower

- Use the **Battle Tower** portal in the Lobby. The portal model in Team Create is tagged
  `TowerPortal`. Its PrimaryPart holds the entry prompt. The Tower gate, build, showdown
  and results share a sky-island shrine 5,000 studs above the Lobby. The island has
  violet cobblestone, a magenta portal, shrine banners and white-blue braziers.
  The server streams the arena around `Workspace.TowerArena.TowerArenaAnchor` before
  showing the gate. The camera and daylight change locally. A local avatar stands
  on the floor seal while the real character stays frozen and hidden at the lobby portal.
  Leaving releases the character and restores the lobby camera and lighting.
  The shrine source is `assets/ui/tower-arena.blend`.
- The gate shows the next floor, its boss, and the player's headshot on a milestone
  rail at 10, 25, 50, 75 and 100. The shrine plate shows that player's floor.
  ENTER starts a shared-clock 3–2–1–GO countdown while the arena blurs and the
  gate controls fade. Reduced effects skips the blur and pops. The boss uses one
  roster card for all five stats. Bosses are distinct and ordered by increasing
  total stats. The boss's values and average are public in Tower.
- After the ready countdown, the server rolls five distinct cards. Assign each to a
  free stat within 20 seconds. A timeout uses a random free stat. There are no free
  rerolls: each floor draws 15 spare cards for paid rerolls, and rerolling keeps the
  current timer running. The player's numbers stay hidden until the showdown, unless
  they buy REVEAL ALL (below).
- Build-screen tools, bought with Robux through the shared paid-action checkout (one
  prompt at a time, receipts processed once, everything re-checked by the server when the
  receipt arrives; if it no longer applies, for example the round ended during the
  prompt, the player keeps one free retry of that tool instead):
  - **REROLL (R$5 each)**: a new card from the floor's unused pool, with the spin again.
    Any number per round while spare cards remain (one stays reserved for each round
    still to come); the button greys out when none are left.
  - **REVEAL ALL (R$15, once per floor)**: the paid exception to hidden numbers. The
    server sends the stats of the cards already rolled (the current one and the placed
    ones), then each new roll's, to that player only, for the rest of the floor. Never
    the unused pool. They show as small numbers next to the slots and under the card.
  - **SEE BEST (R$9, per card)**: the server picks the free slot where the current card's
    stat is highest; that slot gets a gold outline and a pulsing "BEST!" until the card is
    placed. The number itself stays hidden.
  - **ROLL ODDS (free)**: the ROLL CHANCES panel lists each rarity's share of the floor's
    unused pool, the odds for the next roll or reroll. There is no luck system.
  Product ids live in `MatchTools` (`TowerRerollProductId`, `TowerRevealProductId`,
  `TowerSeeBestProductId`); 0 shows the button as UNAVAILABLE. Studio shows "Robux
  purchases are unavailable here." The free-retry fallback is saved in the
  MatchToolWalletV1 data store, so changes here touch saving.
- The build screen: "BATTLE TOWER / FLOOR N" with the round timer under it (pulses,
  red in the last 5 s); the rolled card big in the centre with its rarity frame; the five
  stat slots in one row (Strength, Speed, Abilities, IQ, Durability), each "+" until
  filled, then the card's mini portrait and name; the boss on the right (card, five
  stats, AVG); a status line ("GET READY!", "ROLLING…", "YOU ROLLED <NAME>"); and REVEAL
  ALL (R$15), REROLL (R$5) and SEE BEST (R$9) with a ROLL ODDS pill. Each roll plays the
  duel build's cosmetic spin and lands on the server's card; a placed card flies into its
  slot. Both build screens share this motion (`BuildMotion`). Reduced effects shows cards
  without spins or flights.
- Beat the boss's average to clear the floor. A tie or loss stays on the same floor
  with a free retry. Clears pay $25 on floor one and $2 more per floor ($223 on floor
  100, $12,400 for the whole Tower), so duels stay the main source of cash. Floor 100
  ends with **Tower Complete**. Leaving retains saved progress.
- Bosses follow a difficulty curve (`Config.TowerBossCurve`): a target stat average per
  floor, from 54 on floor 1 through 67 on floor 25 and 74 on floor 50 to 85 on floor 100.
  Each floor takes the weakest unused card that reaches its target, so every boss is
  different and no floor is weaker than the one before. Floor 25 should already take a
  good player more than one try, and floor 100 is meant to be nearly impossible.
- The showdown and results are the match screens (`BattleView`) with the boss as the
  opponent: its card portrait is the avatar, its name is red, and all five of its stats
  come from the one boss card. The face-off reads SHOWDOWN with the countdown and FIGHT!,
  the clashes run as in a match, and the loser's column drops out. The results show the
  player's side first under **DEFEATED** (red, for a loss or tie), **FLOOR N CLEARED!**
  or **TOWER COMPLETE!**; FLIP shows the boss under **BOSS**, with the crown when the boss
  won. Grades are the usual S/A/B/C (C is the lowest). A clear shows the cash reward under
  the radar, counting up, with the next floor's reward. Buttons: RETRY + LEAVE after a
  loss or tie, NEXT FLOOR + LEAVE after a clear, RETRY SAVE if the save failed, and LEAVE
  only for Tower Complete; there is no rematch vote.
- RETRY and NEXT FLOOR go straight into the ready countdown (3-2-1-GO over the blurred
  arena) and a new build. Results LEAVE returns to the gate with the floor and rail
  updated; the gate's LEAVE (or LEAVE during the fight) exits to the Lobby. The arena
  stays behind every tower screen.
- The 39-Robux Skip Tower Floor product grants one saved skip. Redeem it at the gate
  to move up one floor and collect that floor's full cash reward. Floor 100 hides
  SKIP FLOOR and must be cleared in battle. Receipts for the legacy 9-Robux product
  still grant the same saved credit. The server deduplicates receipts and saves skip
  redemption, advancement and reward together. Verify checkout and persistence in a
  private published test before offering the new product.

## Daily return card and reminder

After a completed Duel, Party, Play With AI match (including a loss or draw), or
first tutorial completion, the server queues a card for the next clear lobby visit.
The client waits 0.8 seconds after the results close. Tables, Tower, menus and
checkout delay it. Forfeits, cancellations, Tower, tutorial skips and replays
do not qualify. The server records the display once per UTC day. X, back or
gamepad B dismisses it. CLAIM uses the regular Daily request and waits for
confirmation. Both previews use the Daily prize catalog, including streak resets,
Ferncraft and the cash substitution for an owned chair. Once claimed, tomorrow’s
reward is featured. REMIND ME and the Daily bell share Roblox's opt-in prompt.
Roblox controls eligibility. Opt-in grants no reward.

The existing profile saves comeBackDay and reminderDay (UTC days, default -1),
reminderId (empty string) and reminderAt (Unix seconds, default 0). The last
three stay server-only. ReminderService checks Roblox opt-in after eligible results
and prompt closure. It schedules DailyReminder 24 hours ahead once per UTC day,
checks for an existing scheduled reminder, and cancels a pending reminder when
its reward day is claimed early, including paid daily claims, then schedules the
next one. Expired IDs clear
locally. A daily-reminder launch opens Daily once in the loaded lobby if unclaimed,
after onboarding. The card works independently of HTTP configuration.
On joining and after each check the server publishes the player's real preference as the
NotificationsOn attribute; the bell and REMIND ME hide when it is on. The bell stays for
everyone whose notifications are off, including after a no; if Roblox won't show its prompt
again yet, pressing it explains where to turn them on. Failed API calls warn once per problem and server, prefixed
[Reminder], and appear in Creator Dashboard → Monitoring → Error report.

### Reminder setup

1. In Creator Dashboard, select the experience → Engagement → Notifications.
   Create **DailyReminder** with “Your daily reward is ready! Claim it and build a new fighter.”
2. Copy the Asset ID into Config.ReminderMessageId as a string.
3. Create an Open Cloud API key scoped to this experience with only
   user.user-notification:read and user.user-notification:write.
4. Store it as NOTIFICATIONS_API_KEY in the experience secrets store for apis.roblox.com.
5. In Studio → Experience Settings → Security enable Allow HTTP Requests.
6. Publish. Test the profile changes on a separate published place first. Studio
   disables scheduling. Check opt-in, delivery, cancellation and rejoin in a published
   test experience with its own message and secret. See the [Roblox guide](https://create.roblox.com/docs/production/promotion/experience-notifications).

## Analytics

- **ComeBackCard** records daily streak with Result - Shown / Claimed / RemindPressed
  once each per card. **ReminderScheduled** counts API-confirmed creations (1).
  **ReminderJoin** records the daily streak on a daily-reminder launch.

All `AnalyticsService` calls go through `src/server/Analytics.luau` (server only, wrapped in
`pcall`, logged after the change is real). Roblox records them only from the published game;
they appear about a day later under Creator Dashboard → Analytics. Never rename an event, a
step or a field value: renaming splits the dashboard history. Roblox already tracks joins,
DAU, session length, retention, Robux revenue, developer product sales and join source.

- **Economy:** one currency, `Cash` (amount always positive, balance after the change).
  - Sources: `daily`, `playtime-<tier>`, `group` (TimedReward); `quest-<id>`, `match-win`,
    `match-play`, `bot-win`, `index-<cardId>`, `tower-clear` (Gameplay); `tutorial`
    (Onboarding); `tower-skip`, `cashpack-<id>`, and `daily` from the Skip Day / Claim All
    products (IAP); `bundle-<offerId>` (Shop, cash inside an offer bought with cash).
  - Sinks: `chair-<id>`, `offer-<id>` (Shop).
  - Not logged: the Tower ledger merge on save, the Studio owner cash reset and auction
    budgets (per-match money). The Tower and Robux product writes log once, after the save
    is confirmed.
- **Funnels:** the onboarding funnel (the tutorial: 1 Joined, 2 Seated, 3 First Bid,
  4 Auction Done, 5 First Placement, 6 Showdown, 7 Tutorial Complete, 8 Back In Lobby) and
  the recurring `Match` funnel for every human player in Duel, Party and Play With AI (one
  session ID per player per match): 1 Match Started, 2 Auction Started, 3 Build Started,
  4 Showdown Started, 5 Result Seen, 6 Rematch Pressed. Fields: `Mode - Duel / AI / Party`,
  `BotLevel - <n>` or `BotLevel - none`, `Universe - <name>` (`pending` on step 1).
- **Custom events:**
  - `MatchResult` (value: the build average, 0 for a forfeit): mode,
    `Outcome - Win / Loss / Tie / ForfeitWin`, bot level.
  - `BotLevelUp` (value: the new level): `Level - <n>`.
  - `TowerFloor` (value: the floor): `Outcome - Clear / Loss / Skip` (a tie is a loss),
    `Band - 1-10 / 11-25 / 26-50 / 51-75 / 76-100`.
  - `SessionMatches` (value: matches finished this visit, logged on leaving if at least 1):
    mode of the last match.
  - `ChairUnlocked` (a daily or playtime prize that is a chair): `Source - Daily / Playtime`.
  - `TutorialSkipped` (value: the tutorial step).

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
  imageRect when present, and rarity) until the game reveals its stats.
- **Timers live on the server.** The client may show a countdown, but the server decides
  when a phase ends.
- Each table runs its own match independently; a server will host several tables at once.
- If a player leaves mid-match, the server must end or resolve the match cleanly (see
  open questions).
- Match tuning (budget, timers, team size, bid increments, auto-fill price and rarity
  thresholds) lives in `src/shared/Config.luau`. Character stats live in
  `src/server/Data/Characters.json`.

## Look & feel

- **Loading screen** (ReplicatedFirst, replaces Roblox's default): a deep-navy screen with
  the title (`Config.GameTitle`, "BID & BUILD THE STRONGEST!"), one character card from the
  public card list changing every ~0.2 s with its rarity border, and a thin blue progress bar:
  "Loading assets X/Y" (UI sheets and portraits preloading), "Preparing the table…" (game,
  character, lobby HUD, first profile), "Ready!", then a 0.4 s fade into the lobby. SKIP
  appears after ~2.3 s; a 25 s timeout always closes it. Roblox's chat, player list and
  backpack are hidden while it shows, and lobby popups wait until it has closed.

Target: the bright, loud, chunky look of popular Roblox simulator games: thick outlines,
big bold text, glossy 3D icons, lots of pop-in animation. **Our own version of it:**
use our palette, icons, wording and layouts below. Don't copy another game's screens,
button names, icons or leaderboard/bundle designs, even when using one as reference.

Decided 2026-12-07 (from reference screenshots): restyle what exists first (match
screens + a basic HUD); shop, skins, leaderboards etc. are later features, built
directly in this style.

The expanded lobby in Team Create has a dedicated ranking promenade, a chair
showroom, and a separate alcove for the Prism Gate. The Shop lists the same
chair skins as the showroom. `src/shared/ChairBlueprints.json` holds
the Roblox preview and equipped-chair geometry. The chair names are cosmetic,
so existing ownership and prices still use the same IDs.
The chair showcase has cash-priced skins from `assets/ui/showcase-chairs.blend`
and **Frost & Flame**, the first Robux-priced chair. It is a block armchair
with a solid ice mesh on one side and solid glowing flame meshes on the other. Small
fire puffs, sparks, faint mist and a flickering light come off it in the showcase and
at tables (off with reduced effects; previews show only the solid meshes). Table seats
use a version with shorter legs. Its meshes come from
`assets/ui/frostflame-v2-meshes.fbx`, and the place keeps them in
`ReplicatedStorage.ChairMeshes`. The Shop and showcase offer the same 30 Robux purchase.
The server saves ownership and equips it when it confirms the developer-product
receipt. The chair appears in the Skins locker once owned.
The chairs float with their cushions
about 4.5 studs above the lobby floor. Walk up to a chair to buy it at
its catalog price or equip it if owned. Cash-priced chairs can be bought at any
time from the showcase or Shop. Bundle and reward unlocks keep their existing rules.
The leaderboards display live cash, wins, streak, playtime and Tower progress.
Each is a slate monument (built by `LeaderboardService`, replacing the Studio
kiosks at runtime) with medal rows for the top three, headshots, and a list that
scrolls past the visible rows. A podium to the right of each board shows the #1
player's Roblox avatar with their @username, or a placeholder if it can't load.
The concourse has displays for the Bundle Boutique, Playtime Gift and Challenger Vote.

The lobby uses color-coded panels, illustrated offer and reward cards, and an
Index with rarity tabs and cards sorted by anime series. The build places the two
purchase buttons below the
fighters and dims the screen during checkout.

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

Card rarity colours are Legendary gold to orange, Epic purple, Rare sky blue, and Common white and grey.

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
- The auction centers the card, with the universe and lot above and the bid and timer below.
  Battle keeps its title and timer at the top and the VS in the middle. Actions sit along
  the bottom. Verse selection puts the timer and
  instruction below its title-art grid.
- Each player has a side colour: **you = blue, opponent = red**.

### Icons and art
- Glossy, chunky 3D icons rendered in Blender (`assets/ui/`), saturated colours, strong
  highlights, navy outline. Packed into image sheets (`Art.luau`).
- The auction, Index, placement, team rails, battle and Tower share the square rarity
  card. Common has a static outline, Rare has orbiting sparks, Epic has purple energy,
  and Legendary has fire. Reduced effects uses static frames. The frame atlases come
  from `assets/ui/rarity_frames.py` and are packed in `assets/ui/index-frames.blend`.

### Motion
- Things pop in (Back/Bounce easing), numbers count up, wins get confetti and a crown.
- Keep animations short (≤ 0.5 s) so they never slow the game down.
- The match has original cues for accepted bids, sales, assignments, the build sweep,
  clashes and wins.
  The speaker button next to Roblox's top-bar controls toggles game audio in the
  lobby and during matches. Sound starts On each session. The source audio is in
  `assets/ui/audio`.
- The lobby's top-bar pills, left to right: **Invite** (two chibi friends with a "+",
  opens Roblox's friend invite prompt; icon source `assets/ui/invite_icon.py`),
  **Daily Rewards** and **Quests**.

## Characters and art

The cards use characters from **existing anime series**.

All cards live in **`src/server/Data/Characters.json`**: server only, so players can't read
the stats (Rojo turns it into the ModuleScript `ServerScriptService.Server.Data.Characters`,
which returns the list as a table). Use it through `src/server/Data/Cards.luau` (rarities,
random draws, public card info). Each entry:

```jsonc
{
  "id": "db-01",            // unique, never reuse or rename: saved data may point to it
  "name": "Goku",
  "anime": "Dragon Ball Z / Super",
  "image": "rbxassetid://78294095386785",
  "imageRect": { "x": 2, "y": 2, "size": 224 },
  "stats": { "strength": 96, "speed": 98, "durability": 95, "ability": 86, "iq": 88 },
  "seriesStats": { "strength": 97, "speed": 99, "durability": 96, "ability": 88, "iq": 93 }
}
```

Balance rules for stats (keep them when adding or editing characters):

- Each stat is an integer from **20–100**. The Multiverse profile compares characters
  across all universes. The series profile compares characters within their own series.
  Score the specific form represented by the card and assess each attribute separately.
- The sum of strength, speed, durability, ability, and IQ for the active profile sets
  rarity. **Legendary** starts at 425, **Epic** at 325, and **Rare** at 250. Lower totals
  are **Common**. IQ stays hidden during play. The thresholds live in
  `Config.CardRarityMinTotals`.
- No character is the best at everything, and some cheaper cards top a category
  (e.g. Levi and Killua for speed), so the auction stays a real choice.

The [Figma portrait gallery](https://www.figma.com/design/6HInjqKNp2KWavmNgjeGJw?node-id=11-2)
holds the individually exportable 224 × 224 character portraits. New portraits use face-only crops from sourced anime character images.
The [dual-profile expansion](https://www.figma.com/design/6HInjqKNp2KWavmNgjeGJw?node-id=44-2)
starts with JoJo. Its Roblox-ready sheets and source references are under
`assets/ui/dual-profile-portraits/`, with card IDs and crop coordinates in `atlas-map.json`.
Roblox packs portraits
into image sheets. The `imageRect` field identifies the square to display on a sheet,
with `x` and `y` measured in pixels from its top-left corner. For an individual Roblox
image, omit `imageRect`. `RarityCard` renders either format.
An empty `image` marks a card awaiting a portrait and uses the existing card fallback.

**UI art** (VS badge, stat icons, crown, trophy, S/A/B/C build-grade badges) is rendered in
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
- **Random draw:** purely random, or a fixed mix of rarities (e.g. at least one Legendary card) so
  matches are not lopsided?
- **Auction:** does money left over matter after the auction?
- **Cards:** should rarity set a starting price in the auction?
- **Lobby:** how many tables? Can people watch a match at a table?
- **Rewards:** does winning give anything (coins, stats) that is saved between sessions?
