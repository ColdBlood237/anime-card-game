# The game

Reference for everyone (people and AI agents) working on this project: what we are
building and why. Coding rules are in `CLAUDE.md`. When this file and a task disagree,
ask the team rather than guessing, and update this file once something is decided.

**Name:** not decided yet ("anime-card-game" is only the repo name).

## In one sentence

A multiplayer Roblox card game where players bid on anime character cards in an auction,
place each card they won into a stat category, then battle: the strongest deck wins.

## The match (core loop)

Every match follows three phases, in this order.

### 1. Auction: bid for cards

- Players are shown cards, each with an anime character on it.
- Every player starts the match with the **same budget**.
- Players bid on the card on offer; the **highest bid wins the card** and that amount is
  taken from the winner's budget.
- The phase ends when everyone has their cards.

### 2. Placement: build your deck

- Each player gets **30 seconds** to place each of their cards into a **category**:
  **strength, speed, durability, ability** (the list may grow).
- A card's category decides which of the card's stats counts in the battle.

### 3. Battle

- The decks are compared and the player with the **strongest deck wins**.

## The hub

- A **casino-style** lobby with **tables**.
- A player sits at a table to wait for opponent(s); when the table is full, the match
  starts for the players seated there.

## First release (scope)

Only this, from start to finish:

- Walk around the casino hub, sit at a table, get matched with **one** opponent.
- Play a full **1v1** match: auction, placement, battle, winner shown.
- Return to the hub afterwards.

Out of scope for now unless the team decides otherwise: more than 2 players per table,
card collections or packs that persist between matches, trading, Robux purchases,
progression, leaderboards.

## Rules for building it

- **The server runs the match.** It owns the budgets, the bids, which cards each player
  won, the placements, the 30-second timers and the battle result. Clients only send
  requests ("I bid 50", "put card X in speed") and display what the server tells them.
  Validate every request: is it this player's turn, can they afford the bid, is the card
  theirs, is the timer still running, is the category valid.
- **Timers live on the server.** The client may show a countdown, but the server decides
  when a phase ends.
- Each table runs its own match independently; a server will host several tables at once.
- If a player leaves mid-match, the server must end or resolve the match cleanly (see
  open questions).
- Tuning numbers (budget, timers, card count, stats) go in `src/shared/Config.luau`.

## Characters and art

The cards use characters from **existing anime series**.

Risk to keep in mind: Roblox can remove games or assets for using copyrighted characters
and art without permission, after a complaint from the rights holder. Keep card data
(names, images, stats) in one place, so characters or art can be swapped quickly if needed.

## Open questions

Not decided yet. Do not invent answers in code: ask, then record the decision here.

- **Game name.**
- **Auction:** how many cards are auctioned per match, and how many does each player end
  up with? Starting budget? Minimum bid and bid steps? How long does bidding on one card
  last? Is the auction open (everyone sees bids) or sealed? What happens on a tie, or when
  nobody bids? Can a player run out of budget before having enough cards?
- **Cards:** what stats does a card have (one per category)? Rarity? Where does the card
  list (characters, images, stats) come from?
- **Placement:** one card per category, or several? What happens to cards not placed
  when the 30 seconds run out?
- **Battle:** how exactly is "strongest deck" calculated (sum of stats, category by
  category, rounds)? Is the battle animated or just a result screen? What happens on a
  draw?
- **Hub:** how many tables? Can people watch a match at a table?
- **Leaving:** what happens if a player disconnects or leaves during a match?
- **Rewards:** does winning give anything (coins, stats) that is saved between sessions?
