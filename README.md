# Bandido with Jai

v0.1 (First viable autoplay, November 2026)

Read below for technical information and descriptions.

Also see this blog post:
https://patricksanan.org/bandido.html

## Support

Only expected to work fully on macOS in a bash shell.

Developed and tested with Jai version beta 0.2.029 on a 2026 MacBook Pro
(M5 Max, 64 GB RAM) with macOS 26.6.2 (Tahoe).

## Quickstart

Obtain a working `jai/`.

Run `jai/macos_de-quarantine.sh` if you have not yet.

Update global constants, settings, and defaults in `params.jai`, `first.jai`,
and `main.jai` if desired.

To play interactively:

    ./compile.sh && ./runme

To autoplay:

    ./compile.sh && ./runme -autoplay -games 1000

## About

I wanted an excuse to do something simple in Jai, learning about its idioms
hands-on.

Every time I play Bandido, I end up wondering about simulating it:

- Is it always winnable?
- What are good heuristics for play?
- How do things change if players
  - keep track of exactly which cards are left in the deck? In others' hands?
  - share some quantified subset of information about their hands (e.g. how
    many 1- or 2-exit cards they hold)?
  - play with open hands?
  - can look at the upcoming cards in the deck?

So let's program a minimal implementation and a simple AI, probably not to
answer all or any of those questions definitively, but to get a flavor and have
some fun with this meta-game!

(I used AI assistance, but as the goal is fun and learning, I tried to use this
more to reduce boring work and generate interesting places to play around, as
opposed to doing the fun part of exploring the language and game!)

## The Game

The board is a logically infinite 2D array of cells, indexed by integers `i`
and `j`.

Cells may be occupied. For any occupied cell, some of the 4 edges may be
"open". In normal play, there will be a small number of "active" open edges
between an occupied and unoccupied cell.

A card can be played to occupy two adjacent cells on the board and is defined
by which of its 6 possible exits are open, or equivalently how it decomposes
into two occupied cells. We use the convention that the edge between the two
cells in a card is open, though this shouldn't affect gameplay and could be
optimized away and retained only for drawing the tunnels more nicely.

Card:

    +----2---------- 3 ----+
    |           |          |
    1    X      |          4
    |           |          |
    +--- 6 --------- 5 ----+

In the standard game, there are 2 or 3 of all possible types with 1 to 4 exits.

The game starts with a single special 5- or 6-exit card seeding the board with
two occupied cells.

The `X` sits on the card's "home" square when it's on the board, and it can
have one of 4 orientations (`UP`, `RIGHT`, `DOWN`, `LEFT`).

Also see the map in `game.jai` of how each card maps to two occupied cells in a
reference orientation.

A card may be played with the `X` on an empty home square if there is an
adjacent empty square and, when rotated to cover those two squares, at least
one open edge matches an open edge on the board, and any edges that are
adjacent to occupied squares must be open iff the edge on the board is open.

After playing, any such matching open exits stop being open, and any unmatched
open exits on the card become new "active" open exits on the board.

A small subset of occupied cells are expected to be active, meaning they have
open exits. These will always be adjacent to unoccupied cells.

The game state is:

- An ordered list of players, each represented by a set of cards (a hand)
- A player whose turn it is
- The deck, represented by an ordered list of cards (or a stack of cards and
  its size)
- A mapping from locations `(i, j)` to occupied cells (4 bits, logically)

An important piece of derived state is the (small) set of active cell locations
`(i, j)`. This is useful to keep track of since cards can only be played
adjacent to active cells.

The game ends with a win if there are no open edges on the board, equivalent to
there being no active cells.

The game ends with a loss if the deck is empty and there are no legal moves for
either player.

The active player must play a card from their hand if they can. If they can
play more than one and/or play in more than one location, they may choose. If
they cannot play, they may discard their hand and draw a new one. The rules
don't precisely specify this, but we'll assume that:

- The hand is shuffled and placed on the bottom of the deck.
- A new hand (3 cards in the standard game) is drawn, which may include the
  cards just placed on the bottom if the deck is small.
- If there are a large number of subsequent redraws, the game ends in a loss.

## Rendering

The simplest rendering just draws tunnels using information about which exits
are open in the occupied cells. Additional information could be retained about
the original card that was played to keep the identity of the cards played
visible.

For drawing convenience, the board can also keep track of the maximum and
minimum coordinates of occupied cells in each direction.

## Automated play

How do we make a choice amongst available moves? After some initial fiddling, I
arrived at an initial goal to provide automated next-move suggestions which:

1. Win >99% of the time when blindly followed.
2. Doesn't rely on cheating by looking at hidden cards in the deck or
   opponents' hands.
3. Are computed quickly enough to offer live suggestions when playing
   interactively on my laptop.

The approach here was arrived at by fooling around. AI assistance was certainly
used, but not in terms of high-level approaches, mostly in terms of automated
investigations and asking for blatantly suboptimal or buggy implementations. It
would be interesting to match this to what I assume is a vast literature on how
you solve this kind of game, but that would have ruined the initial fun!

First, based on observations from playing the physical game (listed below), I
played around defining a heuristic score as a function of the information most
easily available to a player—the board and their hand. I landed on the idea,
intuitive from naive play of the physical game, that the key quantity is the
number of open exits left. This starts at 5 or 6 and you win iff this reaches 0
before the cards run out or no player can play.

However, it's clear that this cannot be the only term in the heuristic, so I
added additional terms to reward things like creating opportunities to play
"bad" cards with many exits, and holding onto "good" 1- and 2-exit cards in the
hand.

This could produce some okay guesses, but the need for some foresight was
obvious.

A natural idea is, for each candidate move, to compute not only the score for
the board created by that move, but the score for all moves after that.

Initially the heuristic score was a sum of terms, but now that we were
searching deeper I wanted the heuristic to be consistent in the sense that it
goes to 0 iff you win. This would mean that with sufficient search depth that
could explore any possible future game state, all you need to do is find a
state where the score is guaranteed to go to 0 and you win, regardless of any
other choice made in computing it. Thus, I changed the heuristic score to
multiply the number of open exits by additional terms for things like creating
spaces for and playing high-exit "bad" cards and for avoiding hard-to-fill
"U-shaped holes".

I had some fun using my AI assistant to build a throwaway harness to jiggle the
parameters, getting some naive optimization for the 2-player game.

The deeper search creates many wrinkles around what information the player
making the choice actually has.

First, while they (theoretically at least) know exactly which cards remain in
the deck and the opponents' hands, they do not know how these cards are
distributed. This is complicated by the fact that they may know or suspect
something about the cards in the other players' hands, from being told or even
in a silent game from observing the gameplay so far.

Second, they don't know exactly what's in the other players' hands, so giving
them access to that to score the second move is cheating in some sense. On the
other hand, the game encourages players to communicate, short of revealing
their entire hands.

The simplest approach seemed to me to be that you are not allowed to provide
the automated analysis with the "real" game state. You have to randomize the
hidden state first, and then it can do whatever it wants to give you a score.
Here, the approach is to repeatedly randomize the hidden state and recursively
score, returning the average. Loss states are assigned an arbitrarily high
score, with the intention that moves with this possibility should never be
chosen over those without it, and that the number of randomizations
("realizations" in the code) is large enough to avoid missing obvious loss
states.

Parameters of the search are the number of levels to recurse, and a maximum
"branch", meaning only the top-scoring moves are recursed upon.

There are three modes to model the communication (or lack thereof) between the
players. One mode randomizes only the deck, simulating playing open-handed. One
randomizes the deck and opponents' hands, simulating no communication (and
throwing away real additional information one could infer about opponents'
hands!). An intermediate mode keeps "good" 1- and 2-exit cards in opponents'
hands, simulating the vaguely realistic situation where people discuss how
strong their hand is to shut down all remaining open exits.

In all of these cases, information is also lost if previous moves involved
discarding a hand and putting it on the bottom of the deck. The solver here
considers unrealistic cases where those cards can jump back to the top of the deck.

The goals above seem to be acheivable for all three modes!

The [associated blog post](https://patricksanan.org/bandido.html) discusses the
results more.

As in the future work noted below, there are many other things we could do, but
that is for a future game.

## Observations to inform heuristics for automated play

- You can only win by playing a card and matching all its exits. This is much
  easier with 1-exit cards, so those are especially valuable.
- 2-exit cards are usually very easy to get rid of, simply extending isolated
  exits.
- If an open cell with an open edge appears, completely surrounded by occupied
  cells, you cannot win because no card can be played on a single cell.
- This can also be true in more general situations where you create a board
  with open exits that cannot be closed by any card (say one that requires 5 or
  6 open exits), or by any card still remaining to be played.
- Voids or "pockets" are prime candidates for being hard or impossible to fill
  with available cards.
- The number of open exits on the board is a good indicator of progress.
- It's better to try and "use up your bad (high-exit) pieces" and save up
  "good" (low-exit) pieces to go in for the win.
- Players should all "go for the win" at the same time.
- You want to create situations where a "bad" piece can close multiple open
  exits on the board.
  - Several pieces have two openings on the long side, so preserving places for
    those is helpful, as "H", "U", or "(mirrored) merge" can be nicely played.
  - All of the 4-exit pieces except "H" have a "corner" (12 of 16), so creating
    openings for those is helpful.
- Distribution of open exits matters, as openings close together may be
  simultaneously closed.
- The goodness of an individual play can partially be characterized by how it
  reduces the number of open exits on the board and in players' hands, or how
  it creates more potential to do this.
- Generally you should try and keep compact nests of "bad" cards near the
  beginning, to try and use them to cancel each other, giving you a
  concentration of "good" cards (2- and 1-exit cards), enough to win.
- Beyond the obvious 1x1 void with an open exit mentioned in the rules, there
  are other unwinnable situations where an open exit cannot possibly be closed.
  This could be because it would require a card that doesn't exist (like a 5-
  or 6-exit card to fill a 2-cell void) or that all compatible cards have
  already been played.

## Future ideas

- Adjust hand-based heuristics or think more about how to properly scale for
  different numbers of players, since these weights were tuned for 2 players,
  and scale with the total number of cards.
- Further examination of lost games for inspiration. Are these at some point
  making moves I wouldn't do as a human player?
  - Most obvious one: losses are usually due to unfillable pockets, which can
    be rewarded by the current heuristics, even though obviously a risky play
    to a human. The AI knows which cards are left so can if desired compute
    when it's created an actually impossible-to-fill void. This and/or
    heuristics tweaks that try to avoid creating voids, even while encouraging
    merge opportunities, sounds interesting to investigate.
- Be smarter about the realizations.
  - A useful first step here, also helpful to just choose the realizations
    parameter, is to store and visualize more about the distribution of scores
    for each move over different realizations, beyond the mean. What is the
    variance (there exists a stable online algorithm)? How much do the
    distributions overlap?, etc.
  - If a move has a high score after a few realizations, it's unlikely to be
    the best so we are wasting a lot of time getting precision. One could
    perhaps work with a thread pool/group and dispatch individual games
    (instead of statically-sized move-level batches as now). As these are
    processed you could dynamically decide if more realizations are required to
    choose the best move, based on the statistics gathered so far. This could
    be a simple CLT-based estimate of the confidence in the estimated means,
    which only requires the number of realizations so far. As a first
    experiment, could work in bulk-synchronous rounds of ~30 realizations, only
    performing more in cases required to disambiguate between the current top
    candidate and other candidates with overlapping score distributions.
- Optimization: rotationally symmetric cards (e.g. "H") don't need to be
  checked in 4 orientations, just two!
- Be smarter about search:
  - Understand how to choose max branch factor. Low values seem to work okay,
    but can we quantify directly how often the pruning makes us miss a move
    that would have scored higher with more depth?
  - Consider not counting forced moves (only one option) against search depth.
- Explore interplayer communication options more:
  - Another mode where opponents reveal how many "good" cards they have, and
    "good" and "bad" cards are correctly randomized in a mode similar to the
    current "reveal some cards" mode.
  - Explicit "trying to finish" or not flags for each player.
- Do some metaprogramming for lightweight time/memory profiling (note you need
  per-thread counters).
- Optimize by incrementally computing board features instead of recomputing (as
  in avoiding copying games, easily checked for correctness).
  - Used in both scoring and checking for unwinnable games.
- As the board cannot ever get very big, consider replacing the hash table for
  occupied cells with a 2D array.
- Actual graphics and watch autoplay play.
- Principled optimization of analysis parameters (with the exception of some
  semi-automated jiggling of the heuristic weights, this has been ad hoc).
- Of course, understand what might be provable about the game always being winnable!
