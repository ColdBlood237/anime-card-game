# The game

Reference for everyone (people and AI agents) working on this project: what we are
building and why. Coding rules are in `CLAUDE.md`. When this file and a task disagree,
ask the team rather than guessing, and update this file once something is decided.

**Name:** not decided yet ("anime-card-game" is only the repo name).

## In one sentence

A multiplayer Roblox card game where players bid on anime character cards in an auction,
place each card they won into a stat category, then battle: the strongest deck wins.

## The match (core loop)

Every match starts with a vote, then follows three phases, in this order.

### 0. Universe vote

- Before the match, the players at the table **vote for the universe** the cards come from:
  a single series (e.g. **Naruto**, **Dragon Ball**) or **Multiverse**, which uses every
  card from every series.
- A universe is a value of the cards' `anime` field, so every card of one series must use
  exactly the same `anime` text.
- **Options:** Naruto, One Piece, Dragon Ball and Multiverse. The list is in
  `src/server/Data/Universes.luau`; add a series there once it has enough cards.
- **A series needs more than 10 cards** (5 per player × 2) for any bidding to happen;
  15+ is better. Naruto, One Piece and Dragon Ball have exactly 10 today, so in those
  universes every card is dealt at random (see the auction) until more are added.
- Players have **15 seconds** to vote; the vote ends early once everyone has voted.
  Players can change their vote until then.
- **Most votes wins. A tie is broken at random** between the tied universes. **No votes
  at all means Multiverse.**
- If a player stands up or leaves during the match, the match is cancelled.

### 1. Auction: bid for cards

- **Every player ends the auction with exactly 5 cards.** A player who has 5 is done and
  can't bid any more.
- The chosen universe's cards are **shuffled into a deck** and offered from the top, so
  every match is different. No card appears twice in one match.
- Players are shown cards, each with an anime character on it. Players see each card's
  **tier (S/A/B/C) but not its stats**; stats are revealed **only in the battle**.
  Knowing the characters is part of the game.
- Every player starts the match with the **same budget: $250M**. (In code all money is
  counted in millions: `250` = $250M.)
- Cards are auctioned **one at a time**. Bidding on a card lasts **10 seconds**, and the
  bids are open: everyone sees the current bid and who made it.
- A bid **raises** the current highest bid by **$1M, $2M, $5M, $10M, $25M or $100M** (the
  first bid on a card is just the amount). Every bid **adds 1 second** to the timer
  (e.g. at 5s left, a bid puts it back to 6s).
- A player can **pass** on a card they don't want; passing is final for that card. You
  can't raise your own winning bid, and the highest bidder can't pass.
- The card is sold when the timer runs out, or **right away once every other player is
  out** (passed, can't afford the smallest raise, or already has 5 cards). If nobody bids,
  the card is **discarded for good** and the next one comes up at once.
- The **highest bid wins the card** and that amount is taken from the winner's budget.
- **Dealing:** when only one player is still missing cards, they immediately get the
  rest **dealt at random, for free**. The same happens to everyone still missing cards
  when the deck has only just enough cards left to complete every hand.
- Money is only for this match: everyone starts the next match with $250M again.
- At the end, each player sees their 5 cards, how many were dealt, and the money left.

### 2. Placement: build your deck

- Each player puts their 5 cards into the 5 **categories**, **exactly one card per
  category**: **strength, speed, durability, ability, IQ** (the same names as the card
  stats; the list is `src/shared/Categories.luau`).
- Players have **30 seconds in total**, and place at the same time. Each player only sees
  their own lineup, plus the other players' progress (e.g. "3/5 placed"), never their
  choices.
- Click a card, then a category. Placing onto a filled category swaps the two cards.
- **Lock in** (once all cards are placed) is final; when everyone has locked in, the
  phase ends early.
- When time runs out, **unplaced cards go into the empty categories at random**.
- Stats stay hidden during placement: players place by what they know of the characters.
- A card's category decides which of the card's stats counts in the battle.

### 3. Battle

- The decks are compared and the player with the **strongest deck wins**.

## The hub

- A **casino-style** lobby with **tables**.
- A player sits at a table to wait for opponent(s); when the table is full, the match
  starts for the players seated there.
- How tables are built (in Studio, `Workspace.Casino["Card Tables"]`): each table is a
  Model tagged **`GameTable`** containing one invisible **`Seat`** part per chair (`Seat1`,
  `Seat2`), placed on the chair and facing the table. `TableService` finds tables by the
  tag, puts a "Sit & Play" prompt on each free seat and knows who is seated where. A new
  table only needs the tag and its Seats: no code change.

## First release (scope)

Only this, from start to finish:

- Walk around the casino hub, sit at a table, get matched with **one** opponent.
- Play a full **1v1** match: universe vote, auction, placement, battle, winner shown.
- Return to the hub afterwards.

Out of scope for now unless the team decides otherwise: more than 2 players per table,
card collections or packs that persist between matches, trading, Robux purchases,
progression, leaderboards.

## Rules for building it

- **The server runs the match.** It owns the votes, the random card draw, the budgets,
  the bids, which cards each player won, the placements, the 30-second timers and the
  battle result. Clients only send requests ("I vote Naruto", "I bid 50", "put card X in
  speed") and display what the server tells them. Validate every request: is the universe
  one of the options, is it this player's turn, can they afford the bid, is the card
  theirs, is the timer still running, is the category valid.
- **Randomness happens on the server** (use `Random.new()` there). The client never picks
  or sees cards before the server reveals them.
- **Hidden stats stay on the server.** Anything in `ReplicatedStorage` can be read by
  every client (and exploiters), so the card data lives server-side and the server sends
  clients a public version of a card (`Cards.ToPublic`: id, name, anime, image, tier) until
  the game reveals its stats.
- **Timers live on the server.** The client may show a countdown, but the server decides
  when a phase ends.
- Each table runs its own match independently; a server will host several tables at once.
- If a player leaves mid-match, the server must end or resolve the match cleanly (see
  open questions).
- Tuning numbers (budget, timers, card count, stats) go in `src/shared/Config.luau`.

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
  "image": "PLACEHOLDER",   // later: the Roblox asset id of the card art
  "stats": { "strength": 96, "speed": 92, "durability": 70, "ability": 40, "iq": 30 }
}
```

Balance rules for stats (keep them when adding or editing characters):

- Each stat is **20–100**. Every character has one or two standout stats and at least
  one clear weakness (50 or below), so where a card is placed matters.
- The total of the **four fighting stats** (strength, speed, durability, ability) sets
  the tier: **S ≈ 300, A ≈ 270, B ≈ 245, C ≈ 220**. The tier is computed from that total
  (thresholds in `Config.CardTierMinTotals`), not stored per card.
- **IQ does not count toward the tier.** It is a hidden factor: a cheap card can be a top
  IQ pick (Armin is C tier with 98 IQ), which rewards knowing the characters. Score IQ
  by popular fan opinion, 20–100 like the other stats.
- No character is the best at everything, and some cheaper cards top a category
  (e.g. Levi and Killua for speed), so the auction stays a real choice.

On screen, every card is drawn by `src/client/UI/CardView.luau` (tier-colored border and
badge, art or initials while there is no image, name, series, and the stats or "Stats
hidden"). Change the card's look there only.

Risk to keep in mind: Roblox can remove games or assets for using copyrighted characters
and art without permission, after a complaint from the rights holder. Keep card data
(names, images, stats) in one place, so characters or art can be swapped quickly if needed.

## Open questions

Not decided yet. Do not invent answers in code: ask, then record the decision here.

- **Game name.**
- **Universe vote:** should small series be grouped into one option?
- **Deck order:** purely random, or arranged (e.g. spread the S cards out) so matches are
  not lopsided?
- **Cards:** should the tier set a starting price in the auction? Card art: where it comes
  from and who uploads it.
- **Battle:** how exactly is "strongest deck" calculated (sum of stats, category by
  category, rounds)? Is the battle animated or just a result screen? What happens on a
  draw?
- **Hub:** how many tables? Can people watch a match at a table?
- **Leaving:** for now the match is cancelled when a player stands up or leaves. Once
  matches have stakes, should the player who stays win instead?
- **Rewards:** does winning give anything (coins, stats) that is saved between sessions?
