#import "Basic";
#import "Hash_Table";
#import "Random";

MAX_DECK_SIZE :: 69;
MAX_CONSECUTIVE_PASSES :: 23; // Enough to cycle through the complete deck by 3s

// u16 critical for packed Move representation below
CardType :: enum u16 {
    // 1
    END_STRAIGHT;       // 1
    END_SIDE_L;         // 2
    END_SIDE_R;         // 3

    // 2
    I;                  // 14
    J_L;                // 15
    J_R;                // 13
    CLOSED_T;           // 26
    Z;                  // 25
    S;                  // 36
    CORNER_L;           // 12
    CORNER_R;           // 16
    U;                  // 23

    // 3
    F_L;                // 123
    F_R;                // 156
    AXE_L;              // 134
    AXE_R;              // 124
    CURVED_AXE_L;       // 136
    CURVED_AXE_R;       // 125
    CALTROP;            // 126
    OPEN_T;             // 135
    MERGE_L;            // 236
    MERGE_R;            // 235

    // 4
    HENGE;              // 1234
    HIGH_FIVE_L;        // 1235
    HIGH_FIVE_R;        // 1356
    CURVED_CROSS_L;     // 1236
    CURVED_CROSS_R;     // 1256
    CROSS;              // 1246
    OFFSET_L;           // 1245
    OFFSET_R;           // 1346
    H;                  // 2356

    // 5
    START_5;            // 12356

    // 6
    START_6;            // 123456
}

// 4 bits which define whether a cell
// (as placed on the board after rotation)
// has each of the 4 sides open.
// You could play with Jai's enum_flags here if you liked!
CellType :: struct {
    open_left, open_right, open_up, open_down: bool;
}

CardPart :: enum u8 {
    FIRST;  // "X"
    SECOND; // The other half
}

// u16 to allow for packed Move representation
CardOrientation :: enum u16 {
    UP; 
    RIGHT; 
    DOWN; 
    LEFT;
}

// For each (CardType, CardPart) value, define a static table to a CellType in the reference RIGHT orientation
#assert type_info(CardPart).names.count == 2;
CARD_TYPE_COUNT :: 33;
#assert type_info(CardType).names.count == CARD_TYPE_COUNT;
CARD_MAP :: #run () -> [CARD_TYPE_COUNT][2] CellType {
    map: [CARD_TYPE_COUNT][2] CellType;

    // Helper to define a card based on which of the 6 exits are open.
    // Exits are numbered 1 to 6:
    // 1: Left (FIRST), 2: Up (FIRST), 3: Up (SECOND)
    // 4: Right (SECOND), 5: Down (SECOND), 6: Down (FIRST)
    // The shared edges between FIRST and SECOND are always open.
    def :: (e1: bool, e2: bool, e3: bool, e4: bool, e5: bool, e6: bool) -> [2] CellType {
        res: [2] CellType;
        res[CardPart.FIRST]  = .{open_left=e1, open_right=true, open_up=e2, open_down=e6};
        res[CardPart.SECOND] = .{open_left=true, open_right=e4, open_up=e3, open_down=e5};
        return res;
    }

    // 1 exit
    map[CardType.END_STRAIGHT]   = def(true, false, false, false, false, false); // 1
    map[CardType.END_SIDE_L]     = def(false, true, false, false, false, false); // 2
    map[CardType.END_SIDE_R]     = def(false, false, true, false, false, false); // 3

    // 2 exits
    map[CardType.I]              = def(true, false, false, true, false, false);  // 14
    map[CardType.J_L]            = def(true, false, false, false, true, false);  // 15
    map[CardType.J_R]            = def(true, false, true, false, false, false);  // 13
    map[CardType.CLOSED_T]       = def(false, true, false, false, false, true);  // 26
    map[CardType.Z]              = def(false, true, false, false, true, false);  // 25
    map[CardType.S]              = def(false, false, true, false, false, true);  // 36
    map[CardType.CORNER_L]       = def(true, true, false, false, false, false);  // 12
    map[CardType.CORNER_R]       = def(true, false, false, false, false, true);  // 16
    map[CardType.U]              = def(false, true, true, false, false, false);  // 23

    // 3 exits
    map[CardType.F_L]            = def(true, true, true, false, false, false);   // 123
    map[CardType.F_R]            = def(true, false, false, false, true, true);   // 156
    map[CardType.AXE_L]          = def(true, false, true, true, false, false);   // 134
    map[CardType.AXE_R]          = def(true, true, false, true, false, false);   // 124
    map[CardType.CURVED_AXE_L]   = def(true, false, true, false, false, true);   // 136
    map[CardType.CURVED_AXE_R]   = def(true, true, false, false, true, false);   // 125
    map[CardType.CALTROP]        = def(true, true, false, false, false, true);   // 126
    map[CardType.OPEN_T]         = def(true, false, true, false, true, false);   // 135
    map[CardType.MERGE_L]        = def(false, true, true, false, false, true);   // 236
    map[CardType.MERGE_R]        = def(false, true, true, false, true, false);   // 235

    // 4 exits
    map[CardType.HENGE]          = def(true, true, true, true, false, false);    // 1234
    map[CardType.HIGH_FIVE_L]    = def(true, true, true, false, true, false);    // 1235
    map[CardType.HIGH_FIVE_R]    = def(true, false, true, false, true, true);    // 1356
    map[CardType.CURVED_CROSS_L] = def(true, true, true, false, false, true);    // 1236
    map[CardType.CURVED_CROSS_R] = def(true, true, false, false, true, true);    // 1256
    map[CardType.CROSS]          = def(true, true, false, true, false, true);    // 1246
    map[CardType.OFFSET_L]       = def(true, true, false, true, true, false);    // 1245
    map[CardType.OFFSET_R]       = def(true, false, true, true, false, true);    // 1346
    map[CardType.H]              = def(false, true, true, false, true, true);    // 2356

    // 5 exits
    map[CardType.START_5]        = def(true, true, true, false, true, true);     // 12356

    // 6 exits
    map[CardType.START_6]        = def(true, true, true, true, true, true);      // 123456

    return map;
}();

// Pack two ints together to get something to use in a hash table
CellIndex :: struct {
    union {
        struct {
            i: s16;
            j: s16;
        }
        packed: u32;
    }
}



// A queue for cards backed by a fixed-size circular buffer.
// head and tail are absolute monotonic counts; the physical slot for
// a count c is data[c % MAX_DECK_SIZE]. Live elements: head..tail-1.
// 
// This could be a parameterized/polymorphic type for a general queue with
// a fixed sized buffer (at which point it can go in its own file).
CardQueue :: struct {
    data : [MAX_DECK_SIZE] CardType;
    head : int;  // absolute count of cards drawn so far
    tail : int;  // absolute count of cards pushed so far
}

queue_count    :: (using q: *CardQueue) -> int { return tail - head; }
queue_push_back :: (using q: *CardQueue, card: CardType) {
    assert(queue_count(q) < MAX_DECK_SIZE, "CardQueue overflow");
    data[tail % MAX_DECK_SIZE] = card;
    tail += 1;
}
queue_pop_front :: (using q: *CardQueue) -> CardType {
    assert(head < tail, "queue_pop_front called on empty queue");
    card := data[head % MAX_DECK_SIZE];
    head += 1;
    return card;
}
queue_push_front :: (using q: *CardQueue, card: CardType) {
    // head is always non-negative, because it strictly increases during normal play
    // and only decrements to undo a move
    assert(head > 0, "queue_push_front called when head is 0");
    head -= 1;
    data[head % MAX_DECK_SIZE] = card;
}

// Fisher-Yates shuffle of the live portion, working entirely through
// modular indices so it is correct even when the live region wraps.
queue_shuffle :: (using q: *CardQueue) {
    count := queue_count(q);
    if count <= 1 return;
    for i: 0..count-2 {
        j := i + cast(s64)(random_get() % cast(u64)(count - i));
        ri := (head + i) % MAX_DECK_SIZE;
        rj := (head + j) % MAX_DECK_SIZE;
        temp := data[ri];
        data[ri] = data[rj];
        data[rj] = temp;
    }
}

// Note that for hashing we have a packed representation, 
// which relies on the sizes of the ints backing the enums!
Move :: struct {
    union {
        struct {
            card        : CardType;
            i           : s16;
            j           : s16;
            orientation : CardOrientation;
        }
        packed: u64; // Relies on all 4 entries being 16 bits!
    }
}

// Orders moves by card, i, j, then orientation
compare_moves :: (a: Move, b: Move) -> s64 {
    if a.card != b.card return cast(s64) a.card - cast(s64) b.card;
    if a.i    != b.i    return cast(s64) a.i    - cast(s64) b.i;
    if a.j    != b.j    return cast(s64) a.j    - cast(s64) b.j;
    return cast(s64) a.orientation - cast(s64) b.orientation;
}



UndoRecord :: struct {
    card_was_drawn: bool;
    drawn_card: CardType;
    played_card_index: s64;
    previous_consecutive_passes: int;
}

Game :: struct {
    // Deck of remaining cards
    deck: CardQueue;

    // Ordered list of hands (sets of cards)
    hands: [..] [..] CardType;

    // Whose turn it is
    current_player : int;

    // Number of consecutive passes across players (reset on valid move)
    consecutive_passes : int;

    // Which cells are occupied (only grows during play)
    occupied_cells : Table(u32, CellType);

    // "Active" Cells with open edges (set of packed coordinates)
    active_cells : Table(u32, void);
}

new_deck :: () -> CardQueue {
    deck: CardQueue;

    add_cards :: (deck: *CardQueue, type: CardType, count: int) {
        for 1..count {
            queue_push_back(deck, type);
        }
    }

    // 1 exit (9 cards)
    add_cards(*deck, .END_STRAIGHT, 3);
    add_cards(*deck, .END_SIDE_L, 3);
    add_cards(*deck, .END_SIDE_R, 3);

    // 2 exits (21 cards)
    add_cards(*deck, .I, 2);
    add_cards(*deck, .J_L, 2);
    add_cards(*deck, .J_R, 2);
    add_cards(*deck, .CLOSED_T, 3);
    add_cards(*deck, .Z, 2);
    add_cards(*deck, .S, 2);
    add_cards(*deck, .CORNER_L, 3);
    add_cards(*deck, .CORNER_R, 3);
    add_cards(*deck, .U, 2);

    // 3 exits (21 cards)
    add_cards(*deck, .F_L, 2);
    add_cards(*deck, .F_R, 2);
    add_cards(*deck, .AXE_L, 2);
    add_cards(*deck, .AXE_R, 2);
    add_cards(*deck, .CURVED_AXE_L, 2);
    add_cards(*deck, .CURVED_AXE_R, 2);
    add_cards(*deck, .CALTROP, 3);
    add_cards(*deck, .OPEN_T, 2);
    add_cards(*deck, .MERGE_L, 2);
    add_cards(*deck, .MERGE_R, 2);

    // 4 exits (18 cards)
    add_cards(*deck, .HENGE, 2); 
    add_cards(*deck, .HIGH_FIVE_L, 2);
    add_cards(*deck, .HIGH_FIVE_R, 2);
    add_cards(*deck, .CURVED_CROSS_L, 2);
    add_cards(*deck, .CURVED_CROSS_R, 2);
    add_cards(*deck, .CROSS, 2);
    add_cards(*deck, .OFFSET_L, 2);
    add_cards(*deck, .OFFSET_R, 2);
    add_cards(*deck, .H, 2);

    return deck;
}

// Set up game state for a new game. Allocates memory!
initialize_game :: (game: *Game, start_card: CardType = .START_5, num_players: int = 2) {
    opening_move : Move = {card = start_card, i=0, j=0, orientation=.RIGHT};
    add_card_to_board(game, opening_move);
    // Create the deck
    game.deck = new_deck();
    // Shuffle the deck
    queue_shuffle(*game.deck);

    // Create empty hands
    for 1..num_players {
        empty_hand: [..] CardType;
        array_add(*game.hands, empty_hand);
    }

    // Deal cards from the deck into players' hands
    for p: 0..game.hands.count-1 {
        for 1..3 {
            if queue_count(*game.deck) > 0 {
                array_add(*game.hands[p], queue_pop_front(*game.deck));
            }
        }
    }
}

new_game :: (start_card: CardType = .START_5, num_players: int = 2) -> *Game {
    game := New(Game);
    initialize_game(game, start_card, num_players);
    return game;
}

// In most cases we shouldn't need to bother with this, but rather
// just wipe out an entire pool of memory. We include this so we
// can have more visibility into memory usage.
deinit_game :: (game: *Game) {
    if !game return;
    for * hand: game.hands {
        array_reset(hand);
    }
    array_reset(*game.hands);
    deinit(*game.occupied_cells);
    deinit(*game.active_cells);
}

copy_game :: (src: *Game) -> *Game {

    dst := New(Game);

    // CardQueue contains a fixed inline array [MAX_DECK_SIZE]CardType, so this value copy duplicates all data without sharing pointers.
    // (Note: if CardQueue is refactored to use dynamic allocation, explicit deep copy will be needed here.)
    dst.deck = src.deck;
    dst.current_player = src.current_player; // Scalar value copy
    dst.consecutive_passes = src.consecutive_passes;

    // Deep copy outer hands array and each inner hand dynamic array into new heap allocations
    for hand: src.hands {
        array_copy(array_add(*dst.hands), hand);
    }
    // Deep copy hash tables into new bucket allocations
    for val, key: src.occupied_cells {
        table_set(*dst.occupied_cells, key, val);
    }
    for val, key: src.active_cells {
        table_set(*dst.active_cells, key, val);
    }

    return dst;
}

games_are_equal :: (g1: *Game, g2: *Game) -> bool {
    if g1.current_player != g2.current_player return false;
    if g1.consecutive_passes != g2.consecutive_passes return false;

    if g1.deck.head != g2.deck.head return false;
    if g1.deck.tail != g2.deck.tail return false;
    for i: g1.deck.head..g1.deck.tail-1 {
        if g1.deck.data[i % MAX_DECK_SIZE] != g2.deck.data[i % MAX_DECK_SIZE] return false;
    }

    if g1.hands.count != g2.hands.count return false;
    for p: 0..g1.hands.count-1 {
        h1 := g1.hands[p];
        h2 := g2.hands[p];
        if h1.count != h2.count return false;
        for i: 0..h1.count-1 {
            if h1[i] != h2[i] return false;
        }
    }

    if g1.occupied_cells.count != g2.occupied_cells.count return false;
    for val, key: g1.occupied_cells {
        val2_ptr := table_find_pointer(*g2.occupied_cells, key);
        if !val2_ptr return false;
        val2 := val2_ptr.*;
        if val.open_left != val2.open_left return false;
        if val.open_right != val2.open_right return false;
        if val.open_up != val2.open_up return false;
        if val.open_down != val2.open_down return false;
    }

    if g1.active_cells.count != g2.active_cells.count return false;
    for val, key: g1.active_cells {
        val2_ptr := table_find_pointer(*g2.active_cells, key);
        if !val2_ptr return false;
    }

    return true;
}

// In terms of player visible knowledge, the current state of the
// game is one of many possible states. The order of the cards in the
// deck, in particular, is not known.
// 
// The logic here allows to produce an alternate
// realization of a game, so that analysis can in some way reason
// about the full distribution of possible states, and not rely on
// any information that is hidden from the player making the move.
//
// Initially we just shuffled the deck. This is wrong in several ways
// - This destroys player-visible information and realizes impossible situations if players have had to redraw their hands. They know those cards are at the bottom of the deck.
// - this leaks complete information about the other players' hands
// 
// We also tried shuffling the deck and the other players' hands. This is also wrong:
// - it doesn't account for any knowledge the player actually does have about the other player's hands. In the real game communication is allowed,
// and past play may have nevertheless given some ideas.
// 
// Thus we also include an option to keep opponents' "good" 1- and 2-exit cards fixed
// while shuffling their remaining (> 2-exit) cards with the deck and redealing only
// > 2-exit cards to fill those slots, modelling situations where players reveal which
// 1- and 2-exit cards they hold.

GameUnseenState :: struct {
    deck: CardQueue;
    hands: [..] [..] CardType;
}

backup_unseen_state :: (game: *Game) -> GameUnseenState {
    state: GameUnseenState;
    state.deck = game.deck;
    for h: game.hands {
        array_copy(array_add(*state.hands), h);
    }
    return state;
}

restore_unseen_state :: (game: *Game, state: *GameUnseenState) {
    game.deck = state.deck;
    for p: 0..game.hands.count-1 {
        game.hands[p].count = 0;
        for card: state.hands[p] {
            array_add(*game.hands[p], card);
        }
    }
}

free_unseen_state :: (state: *GameUnseenState) {
    for *h: state.hands {
        array_reset(h);
    }
    array_free(state.hands);
}

rerealize_game :: (using game: *Game, mode: RerealizationMode = .RANDOMIZE_OPPONENTS_HAND) {

    if mode == .INVARIANT_OPPONENTS_HAND {
        // We know exactly what the opponents have, so the hidden state is just the deck.
        // Shuffle the deck and leave the opponents' hands alone.
        queue_shuffle(*deck);
        return;
    }

    // We are determinizing the hidden state (Perfect Information Monte Carlo).
    // The current player knows their hand and the board, but not the deck or the other players' hands.
    // So we combine all unknown cards, shuffle, and redeal the other players' hands.

    // Store original hand sizes for redealing
    hand_counts: [..] int;
    defer array_free(hand_counts);

    // 1. Gather all unknown cards (from non-current players) back into the deck
    for p: 0..hands.count-1 {
        if p == current_player {
            array_add(*hand_counts, 0); // Don't care
            continue;
        }
        
        hand := *hands[p];
        array_add(*hand_counts, hand.count);
        
        if mode == .RANDOMIZE_SOME_CARDS {
            // Only gather cards with > 2 exits
            new_hand: [..] CardType;
            for card: hand.* {
                if card_exit_count(card) > 2 {
                    queue_push_back(*deck, card);
                } else {
                    array_add(*new_hand, card);
                }
            }
            hand.count = 0; // Clear the hand
            for card: new_hand {
                array_add(hand, card);
            }
            array_free(new_hand);
        } else {
            for card: hand.* {
                queue_push_back(*deck, card);
            }
            hand.count = 0; // Clear the hand
        }
    }

    // 2. Shuffle the deck (which now contains all unknown cards)
    queue_shuffle(*deck);

    // 3. Re-deal the same number of cards to the non-current players.
    // In RANDOMIZE_SOME_CARDS, opponents already kept all of their 1- and 2-exit cards,
    // so replacement cards must have > 2 exits (guaranteed to exist in the deck because
    // that exact number of > 2-exit cards was just returned to it in step 1).
    skipped_good_cards := false;
    for p: 0..hands.count-1 {
        if p == current_player continue;
        
        hand := *hands[p];
        count := hand_counts[p];
        while hand.count < count {
            card := queue_pop_front(*deck);
            if mode == .RANDOMIZE_SOME_CARDS && card_exit_count(card) <= 2 {
                queue_push_back(*deck, card);
                skipped_good_cards = true;
            } else {
                array_add(hand, card);
            }
        }
    }
    // Re-shuffle so any skipped 1- and 2-exit cards aren't clustered at the bottom of the deck.
    if skipped_good_cards queue_shuffle(*deck);
}

// Shuffle a hand (slice of CardType) in place.
shuffle :: (cards: [] CardType) {
    if cards.count <= 1 return;
    for i: 0..cards.count-2 {
        j := i + cast(s64)(random_get() % cast(u64)(cards.count - i));
        temp := cards[i];
        cards[i] = cards[j];
        cards[j] = temp;
    }
}

rotate_cell_type :: (using ct: CellType, orientation: CardOrientation) -> CellType {
    if orientation == {
        case .RIGHT; return ct;
        case .UP;    return .{open_left=open_up,    open_right=open_down, open_up=open_right, open_down=open_left};
        case .LEFT;  return .{open_left=open_right, open_right=open_left, open_up=open_down,  open_down=open_up};
        case .DOWN;  return .{open_left=open_down,  open_right=open_up,   open_up=open_left,  open_down=open_right};
    }
    return ct;
}

get_move_cells :: (using move: Move) -> (i1: s16, j1: s16, i2: s16, j2: s16) {
    i2, j2 := i, j;
    if orientation == {
        case .LEFT;  i2 -= 1;
        case .RIGHT; i2 += 1;
        case .DOWN;  j2 -= 1;
        case .UP;    j2 += 1;
    }
    return i, j, i2, j2;
}

// See if you can play a card
can_make_move :: (using game: *Game, using move: Move) -> bool {
    i_first, j_first, i_second, j_second := get_move_cells(move);

    // Check first cell is unoccupied
    idx_first: CellIndex = .{i=i_first, j=j_first};
    if table_find_pointer(*occupied_cells, idx_first.packed) return false;

    // Check second cell is unoccupied
    idx_second: CellIndex = .{i=i_second, j=j_second};
    if table_find_pointer(*occupied_cells, idx_second.packed) return false;

    // Get rotated edge states for both halves
    first_ct  := rotate_cell_type(CARD_MAP[card][CardPart.FIRST], orientation);
    second_ct := rotate_cell_type(CARD_MAP[card][CardPart.SECOND], orientation);

    // We must match at least one open edge to be a legal play (no floating cards)
    matched_open_edge := false;

    // Helper to check a neighbor in a specific direction
    check_neighbor :: (using game: *Game, ni: s16, nj: s16, card_open: bool, neighbor_side: CardOrientation, matched_open_edge: *bool) -> bool {
        n_idx: CellIndex = .{i=ni, j=nj};
        neighbor_ct_ptr := table_find_pointer(*occupied_cells, n_idx.packed);
        if neighbor_ct_ptr {
            neighbor_ct := neighbor_ct_ptr.*;
            neighbor_open := false;
            if neighbor_side == {
                case .LEFT;  neighbor_open = neighbor_ct.open_left;
                case .RIGHT; neighbor_open = neighbor_ct.open_right;
                case .UP;    neighbor_open = neighbor_ct.open_up;
                case .DOWN;  neighbor_open = neighbor_ct.open_down;
            }

            if card_open != neighbor_open return false; // Edge mismatch!
            if card_open && neighbor_open matched_open_edge.* = true; // Open-to-open match
        }
        return true;
    }

    // Check first neighbors
    if !check_neighbor(game, i_first,     j_first + 1, first_ct.open_up,    .DOWN,  *matched_open_edge) return false;
    if !check_neighbor(game, i_first,     j_first - 1, first_ct.open_down,  .UP,    *matched_open_edge) return false;
    if !check_neighbor(game, i_first - 1, j_first,     first_ct.open_left,  .RIGHT, *matched_open_edge) return false;
    if !check_neighbor(game, i_first + 1, j_first,     first_ct.open_right, .LEFT,  *matched_open_edge) return false;

    // Check second neighbors
    if !check_neighbor(game, i_second,     j_second + 1, second_ct.open_up,    .DOWN,  *matched_open_edge) return false;
    if !check_neighbor(game, i_second,     j_second - 1, second_ct.open_down,  .UP,    *matched_open_edge) return false;
    if !check_neighbor(game, i_second - 1, j_second,     second_ct.open_left,  .RIGHT, *matched_open_edge) return false;
    if !check_neighbor(game, i_second + 1, j_second,     second_ct.open_right, .LEFT,  *matched_open_edge) return false;

    return matched_open_edge;
}

update_active_status :: (using game: *Game, ni: s16, nj: s16) {
    idx: CellIndex = .{i=ni, j=nj};
    ct_ptr := table_find_pointer(*occupied_cells, idx.packed);
    if !ct_ptr return;
    
    ct := ct_ptr.*;
    is_active := false;
    check :: (using game: *Game, ni: s16, nj: s16, open: bool, is_active: *bool) {
        if !open return;
        n_idx: CellIndex = .{i=ni, j=nj};
        if !table_find_pointer(*occupied_cells, n_idx.packed) is_active.* = true;
    }
    check(game, ni - 1, nj,     ct.open_left,  *is_active);
    check(game, ni + 1, nj,     ct.open_right, *is_active);
    check(game, ni,     nj + 1, ct.open_up,    *is_active);
    check(game, ni,     nj - 1, ct.open_down,  *is_active);

    the_void: void;
    if is_active  table_set(*active_cells, idx.packed, the_void);
    else          table_remove(*active_cells, idx.packed);
}

update_neighbors_active_status :: (using game: *Game, i1: s16, j1: s16, i2: s16, j2: s16) {
    update_active_status(game, i1 - 1, j1);
    update_active_status(game, i1 + 1, j1);
    update_active_status(game, i1,     j1 + 1);
    update_active_status(game, i1,     j1 - 1);
    update_active_status(game, i2 - 1, j2);
    update_active_status(game, i2 + 1, j2);
    update_active_status(game, i2,     j2 + 1);
    update_active_status(game, i2,     j2 - 1);
}

// Place a card onto the board.
add_card_to_board :: (using game: *Game, using move: Move) {
    first_ct  := rotate_cell_type(CARD_MAP[card][CardPart.FIRST], orientation);
    second_ct := rotate_cell_type(CARD_MAP[card][CardPart.SECOND], orientation);

    i_first, j_first, i_second, j_second := get_move_cells(move);

    // Set occupied cells
    cell_index: CellIndex = {i=i_first, j=j_first};
    assert(table_find_pointer(*occupied_cells, cell_index.packed) == null, "ERROR! Trying to play a card on an already-occupied cell (%, %)! You should have checked first!", i_first, j_first);
    table_set(*occupied_cells, cell_index.packed, first_ct);

    cell_index_second: CellIndex = {i=i_second, j=j_second};
    assert(table_find_pointer(*occupied_cells, cell_index_second.packed) == null, "ERROR! Trying to play a card on an already-occupied cell (%, %)! You should have checked first!", i_second, j_second);
    table_set(*occupied_cells, cell_index_second.packed, second_ct);

    // Also updates (i_first, j_first) and (i_second, j_second), since each is the other's neighbor.
    update_neighbors_active_status(game, i_first, j_first, i_second, j_second);
}

// Remove played card from current player's hand and draw a replacement from the deck if available
remove_card_from_hand_and_draw :: (using game: *Game, card: CardType) -> (drawn: bool, drawn_card: CardType, played_card_index: s64) {
    assert(current_player >= 0 && current_player < hands.count, "Invalid current_player %", current_player);
    
    played_card_index: s64 = -1;
    for c, idx: hands[current_player] {
        if c == card {
            played_card_index = idx;
            break;
        }
    }
    assert(played_card_index != -1, "Card % not found in current player %'s hand!", card, current_player);
    array_ordered_remove_by_index(*hands[current_player], played_card_index);
    
    drawn := false;
    drawn_card: CardType;
    if queue_count(*deck) > 0 {
        drawn_card = queue_pop_front(*deck);
        array_add(*hands[current_player], drawn_card);
        drawn = true;
    }
    return drawn, drawn_card, played_card_index;
}

// One of two main game state updates, for when the player has a valid move
make_move_and_advance :: (using game: *Game, using move: Move) -> UndoRecord {

    record: UndoRecord;
    record.previous_consecutive_passes = consecutive_passes;
    
    record.card_was_drawn, record.drawn_card, record.played_card_index = remove_card_from_hand_and_draw(game, card);
    add_card_to_board(game, move);
    current_player = (current_player + 1) % hands.count;
    consecutive_passes = 0;
    
    return record;
}

remove_card_from_board :: (using game: *Game, using move: Move) {
    i_first, j_first, i_second, j_second := get_move_cells(move);

    idx_first: CellIndex = .{i=i_first, j=j_first};
    idx_second: CellIndex = .{i=i_second, j=j_second};
    
    table_remove(*active_cells, idx_first.packed);
    table_remove(*active_cells, idx_second.packed);
    table_remove(*occupied_cells, idx_first.packed);
    table_remove(*occupied_cells, idx_second.packed);
    
    update_neighbors_active_status(game, i_first, j_first, i_second, j_second);
}

return_card_to_hand_and_undraw :: (using game: *Game, card: CardType, record: UndoRecord) {
    if record.card_was_drawn {
        assert(hands[current_player].count > 0, "Hand is empty but a card was supposedly drawn!");
        drawn_card := hands[current_player][hands[current_player].count - 1];
        assert(drawn_card == record.drawn_card, "The drawn card is not at the end of the hand!");
        hands[current_player].count -= 1; // Remove from end
        
        queue_push_front(*deck, drawn_card);
    }
    
    // Insert the played card back into the hand at played_card_index
    array_insert_at(*hands[current_player], card, record.played_card_index);
}

undo_move_and_unadvance :: (using game: *Game, using move: Move, record: UndoRecord) {
    consecutive_passes = record.previous_consecutive_passes;
    current_player = (current_player - 1 + hands.count) % hands.count;
    
    remove_card_from_board(game, move);
    
    return_card_to_hand_and_undraw(game, card, record);
}

// The second of two main game state updates, for when the player has no valid move
replace_hand_and_advance :: (using game: *Game) {

    consecutive_passes +=1 ;
    // Note: the rules don't specify if you have to shuffle your hand, or if the player can choose how
    // they add the cards to the bottom of the deck. (Shuffling is easier to implement, requiring less user input,
    // but in real life players would likely be able to order the cards without anyone questioning it.)
    shuffle(game.hands[game.current_player]);
    for card: game.hands[game.current_player] {
        queue_push_back(*game.deck, card);
    }
    array_resize(*game.hands[game.current_player], 0);
    for 1..3 {
        if queue_count(*game.deck) > 0 {
            array_add(*game.hands[game.current_player], queue_pop_front(*game.deck));
        }
    }
    current_player = (current_player + 1) % hands.count;
}

// Enumeration of all valid moves for the given player.
// Every valid move must match at least one active open exit (an open side of an active cell
// facing an unoccupied cell), placing either the card's FIRST or SECOND half on that empty cell,
// which we call a target.
find_valid_moves :: (using game: *Game) -> [..] Move {
    moves: [..] Move;

    // Collect each target once, as a packed CellIndex
    targets: [..] u32;
    defer array_free(targets);

    add_target :: (using game: *Game, targets: *[..] u32, ni: s16, nj: s16) {
        n_idx: CellIndex = .{i=ni, j=nj};
        if table_find_pointer(*occupied_cells, n_idx.packed) return;
        array_add_if_unique(targets, n_idx.packed);
    }

    for _, packed_key: active_cells {
        ct_ptr := table_find_pointer(*occupied_cells, packed_key);
        if !ct_ptr continue;
        ct := ct_ptr.*;

        cell: CellIndex;
        cell.packed = packed_key;
        ci := cell.i;
        cj := cell.j;

        if ct.open_up    add_target(game, *targets, ci,     cj + 1);
        if ct.open_down  add_target(game, *targets, ci,     cj - 1);
        if ct.open_left  add_target(game, *targets, ci - 1, cj);
        if ct.open_right add_target(game, *targets, ci + 1, cj);
    }

    ORIENTATIONS :: CardOrientation.[.UP, .DOWN, .LEFT, .RIGHT];

    hand := hands[current_player];
    for packed_target: targets {
        target: CellIndex;
        target.packed = packed_target;

        for card, card_index: hand {
            // Skip a card we've already tried
            if array_find(array_view(hand, 0, card_index), card) continue;

            for orientation: ORIENTATIONS {
                // Case 1: FIRST half of the card is placed on the target
                move1: Move = .{card=card, i=target.i, j=target.j, orientation=orientation};
                if can_make_move(game, move1) array_add(*moves, move1);

                // Case 2: SECOND half of the card is placed on the target.
                // move1 steps from (i1, j1) = target to (i2, j2) by offset (i2 - i1, j2 - j1),
                // so stepping backward by that same offset puts move2's SECOND half on the target.
                i1, j1, i2, j2 := get_move_cells(move1);
                move2: Move = .{card=card, i=i1 - (i2 - i1), j=j1 - (j2 - j1), orientation=orientation};

                // If move2's FIRST half is also on a target, move2 is case 1 for that target, so skip it here.
                // This way each move is generated exactly once.
                move2_first: CellIndex = .{i=move2.i, j=move2.j};
                if array_find(targets, move2_first.packed) continue;

                if can_make_move(game, move2) array_add(*moves, move2);
            }
        }
    }

    return moves;
}


// Checks for unwinnable positions where an active cell has an open exit adjacent to
// an isolated unoccupied cell (all 4 of its orthogonal neighbors are occupied).
// Because every card occupies two adjacent cells, no card can ever be placed on a 1x1 hole
// to close this exit.
//
// This could be extended to check
// for other unwinnable situations where there is no (remaining) card that can possibly close one of the open exits.
// This could either be because it would require a card with 5 or 6 exits, or (assuming perfect memory of the deck composition),
// because all compatible cards have been played already.
is_unwinnable :: (using game: *Game) -> bool {
    is_occupied :: (using game: *Game, ci: s16, cj: s16) -> bool {
        idx: CellIndex = .{i=ci, j=cj};
        return table_find_pointer(*occupied_cells, idx.packed) != null;
    }

    check_exit :: (using game: *Game, ni: s16, nj: s16, is_open: bool) -> bool {
        if !is_open return false;
        if is_occupied(game, ni, nj) return false; // Must be unoccupied

        // Check if all 4 neighbors of (ni, nj) are occupied (isolated 1x1 cell)
        return is_occupied(game, ni - 1, nj) &&
               is_occupied(game, ni + 1, nj) &&
               is_occupied(game, ni, nj + 1) &&
               is_occupied(game, ni, nj - 1);
    }

    for _, packed_key: active_cells {
        cell: CellIndex;
        cell.packed = packed_key;
        ct_ptr := table_find_pointer(*occupied_cells, packed_key);
        if !ct_ptr continue;
        ct := ct_ptr.*;

        if check_exit(game, cell.i - 1, cell.j,     ct.open_left)  return true;
        if check_exit(game, cell.i + 1, cell.j,     ct.open_right) return true;
        if check_exit(game, cell.i,     cell.j + 1, ct.open_up)    return true;
        if check_exit(game, cell.i,     cell.j - 1, ct.open_down)  return true;
    }

    return false;
}

GameStatus :: enum {
    ONGOING;
    WIN;
    LOSS_NO_CARDS;
    LOSS_IMPOSSIBLE_BOARD;
    LOSS_CONSECUTIVE_PASS;
}

get_game_status :: (using game: *Game) -> GameStatus {

    if active_cells.count == 0 return .WIN;
    if is_unwinnable(game) return .LOSS_IMPOSSIBLE_BOARD;

    all_hands_empty := true;
    for hand: hands if hand.count > 0 { all_hands_empty = false; break; }
    if all_hands_empty return .LOSS_NO_CARDS;

    if consecutive_passes >= MAX_CONSECUTIVE_PASSES return .LOSS_CONSECUTIVE_PASS;
    return .ONGOING;
}