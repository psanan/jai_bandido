#import "Basic";
#import "Math";

RerealizationMode :: enum {
    RANDOMIZE_OPPONENTS_HAND;
    INVARIANT_OPPONENTS_HAND;
    RANDOMIZE_SOME_CARDS;
}

// Computes the number of exits (open sides) on a card.
// Each card has 6 possible external exits (excluding the internal connected edge).
// This could be a lookup in a static array.
card_exit_count :: inline (card: CardType) -> int {
    c1 := CARD_MAP[card][CardPart.FIRST];
    c2 := CARD_MAP[card][CardPart.SECOND];
    exits := 0;
    if c1.open_left  exits += 1;
    if c1.open_up    exits += 1;
    if c1.open_down  exits += 1;
    if c2.open_right exits += 1;
    if c2.open_up    exits += 1;
    if c2.open_down  exits += 1;
    return exits;
}

compute_board_features :: (using game: *Game) -> (total_open_exits: s64, merge_opportunities: s64, corner_openings: s64, u_shaped_holes: s64) {

    f_total_open_exits: s64 = 0;       // Primary indicator of progress.
    f_merge_opportunities: s64 = 0;    // Empty cells with >= 2 open exits pointing into them.
    f_corner_openings: s64 = 0;        // Open exits forming a 90-degree corner (good for 4-exit cards).
    f_u_shaped_holes: s64 = 0;         // Empty cells with exactly 3 occupied neighbors and one open exit pointing into them.

    // Evaluate each empty cell that has at least one open exit pointing into it exactly once.
    for _, packed_key: active_cells {
        cell: CellIndex; cell.packed = packed_key;
        ct_ptr := table_find_pointer(*occupied_cells, packed_key);
        if !ct_ptr continue;
        ct := ct_ptr.*;
        
        process_empty_neighbor :: (game: *Game, ci: s16, cj: s16, empty_i: s16, empty_j: s16,
                                   f_total_open_exits: *s64, f_merge_opportunities: *s64, f_corner_openings: *s64, f_u_shaped_holes: *s64) {
            // Return if not empty
            empty_idx: CellIndex = .{i=empty_i, j=empty_j};
            if table_find_pointer(*game.occupied_cells, empty_idx.packed) return;

            get_open_dir :: (game: *Game, i: s16, j: s16, dir: CardOrientation) -> (is_open: bool, is_occupied: bool) {
                idx: CellIndex = .{i=i, j=j};
                ct_ptr := table_find_pointer(*game.occupied_cells, idx.packed);
                if !ct_ptr return false, false;
                if dir == .LEFT return ct_ptr.open_left, true;
                if dir == .RIGHT return ct_ptr.open_right, true;
                if dir == .DOWN return ct_ptr.open_down, true;
                if dir == .UP return ct_ptr.open_up, true;
                return false, true;
            }

            from_left,  from_left_occ  := get_open_dir(game, empty_i - 1, empty_j,     .RIGHT);
            from_right, from_right_occ := get_open_dir(game, empty_i + 1, empty_j,     .LEFT);
            from_down,  from_down_occ  := get_open_dir(game, empty_i,     empty_j - 1, .UP);
            from_up,    from_up_occ    := get_open_dir(game, empty_i,     empty_j + 1, .DOWN);

            // To avoid double-counting, only process this empty cell if the current active cell (ci, cj)
            // is the FIRST active neighbor pointing into it in canonical order (Left, Right, Down, Up).
            if ci == empty_i + 1 && from_left return;
            if cj == empty_j - 1 && (from_left || from_right) return;
            if cj == empty_j + 1 && (from_left || from_right || from_down) return;

            // Count how many open exits point into this empty cell.
            pointing_in := 0;
            
            if from_left  { pointing_in += 1; }
            if from_right { pointing_in += 1; }
            if from_down  { pointing_in += 1; }
            if from_up    { pointing_in += 1; }
            
            f_total_open_exits.* += pointing_in;
            
            if pointing_in >= 2 {
                f_merge_opportunities.* += 1;
                
                // Check if they form a corner (at least one pair of orthogonal pointing-ins)
                if (from_left && from_down) || (from_left && from_up) ||
                   (from_right && from_down) || (from_right && from_up) {
                    f_corner_openings.* += 1;
                }
            }

            occupied_count := 0;

            if from_left_occ  occupied_count += 1;
            if from_right_occ occupied_count += 1;
            if from_down_occ  occupied_count += 1;
            if from_up_occ    occupied_count += 1;

            if occupied_count >= 3 && pointing_in >=1 {
                f_u_shaped_holes.* += 1;
            }

        }
        
        if ct.open_left  process_empty_neighbor(game, cell.i, cell.j, cell.i - 1, cell.j, *f_total_open_exits, *f_merge_opportunities, *f_corner_openings, *f_u_shaped_holes);
        if ct.open_right process_empty_neighbor(game, cell.i, cell.j, cell.i + 1, cell.j, *f_total_open_exits, *f_merge_opportunities, *f_corner_openings, *f_u_shaped_holes);
        if ct.open_down  process_empty_neighbor(game, cell.i, cell.j, cell.i, cell.j - 1, *f_total_open_exits, *f_merge_opportunities, *f_corner_openings, *f_u_shaped_holes);
        if ct.open_up    process_empty_neighbor(game, cell.i, cell.j, cell.i, cell.j + 1, *f_total_open_exits, *f_merge_opportunities, *f_corner_openings, *f_u_shaped_holes);
    }
    
    return f_total_open_exits, f_merge_opportunities, f_corner_openings, f_u_shaped_holes;
}

compute_hand_features :: (using game: *Game) -> (exits_in_hand: s64, finisher_cards: s64, two_exit_cards: s64) {

    f_exits_in_hand: s64 = 0; 
    f_finisher_cards_in_hand: s64 = 0;
    f_two_exit_cards_in_hand: s64 = 0;
    
    for hand: hands {
        for card: hand {
            exits := card_exit_count(card);
            f_exits_in_hand += exits;
            if exits == 1 f_finisher_cards_in_hand += 1;
            if exits == 2 f_two_exit_cards_in_hand += 1;
        }
    }
    
    return f_exits_in_hand, f_finisher_cards_in_hand, f_two_exit_cards_in_hand;
}

is_better_move :: inline (score_a: float, move_a: Move, score_b: float, move_b: Move) -> bool {
    return score_a < score_b || (score_a == score_b && move_a.packed < move_b.packed);
}

// This doesn't free anything! Assumes you're running in a free-all-at-once-later context
score_game :: (using game: *Game, depth: int) -> (score: float, games_scored: s64) {

    local_games_scored: s64 = 1;
    status := get_game_status(game);
    // Set fixed scores for games which are won or lost
    // Note that this breaks the recursion if depth > 0
    if #complete status == {
            case .ONGOING;
                // Continue on with analysis
            case .WIN;
                return 0.0, local_games_scored;
            case .LOSS_IMPOSSIBLE_BOARD; #through;
            case .LOSS_NO_CARDS; #through;
            case .LOSS_CONSECUTIVE_PASS;
                return params.loss_score, local_games_scored;
        }

    if depth > 0 {
        valid_moves := find_valid_moves(game);
        if valid_moves.count == 0 {
            next_game := copy_game(game);
            replace_hand_and_advance(next_game);
            s, gs := score_game(next_game, depth-1);
            return s, local_games_scored + gs;
        } else {
            Move_Score :: struct {
                move: Move;
                score: float;
            }
            move_scores: [..] Move_Score;
            defer array_free(move_scores);

            for move: valid_moves {
                #if TEST_UNDO {
                    original_game_copy := copy_game(game);
                }
                
                record := make_move_and_advance(game, move);
                // Evaluate all moves using the base heuristic (depth 0)
                score, gs := score_game(game, 0); 
                undo_move_and_unadvance(game, move, record);
                
                #if TEST_UNDO {
                    assert(games_are_equal(game, original_game_copy), "Undo failed to restore game state at depth 0 eval!");
                }

                local_games_scored += gs;
                array_add(*move_scores, .{move, score});
            }

            best_score_d0 : float = FLOAT32_INFINITY;
            for ms: move_scores {
                if ms.score < best_score_d0 { best_score_d0 = ms.score; }
            }

            // Optimization: if we're at depth 1, we already know the answer is best_score_d0.
            if depth == 1 {
                return best_score_d0, local_games_scored;
            }

            num_branches := ifx (params.branches <= 0 || move_scores.count < params.branches) then move_scores.count else params.branches;
            
            // Partial selection sort for just the top K moves
            for i: 0..num_branches-1 {
                min_idx := i;
                for j: i+1..move_scores.count-1 {
                    if is_better_move(move_scores[j].score, move_scores[j].move, move_scores[min_idx].score, move_scores[min_idx].move) {
                        min_idx = j;
                    }
                }
                if min_idx != i {
                    temp_ms := move_scores[i];
                    move_scores[i] = move_scores[min_idx];
                    move_scores[min_idx] = temp_ms;
                }
            }

            best_deep_score : float = FLOAT32_INFINITY;
            for i: 0..num_branches-1 {
                best_move := move_scores[i].move;
                
                #if TEST_UNDO {
                    original_game_copy := copy_game(game);
                }
                
                record := make_move_and_advance(game, best_move);
                s, gs := score_game(game, depth-1);
                undo_move_and_unadvance(game, best_move, record);
                
                #if TEST_UNDO {
                    assert(games_are_equal(game, original_game_copy), "Undo failed to restore game state at depth > 0!");
                }

                local_games_scored += gs;
                if s < best_deep_score {
                    best_deep_score = s;
                }
            }
            return best_deep_score, local_games_scored;
        }
    }

    f_total_open_exits, f_merge_opportunities, f_corner_openings, f_u_shaped_holes := compute_board_features(game);
    
    f_exits_in_hand, f_finisher_cards_in_hand, f_two_exit_cards_in_hand := compute_hand_features(game);

    // If w * feature is 1.0, that halves the score. 
    get_bonus_multiplier :: inline (w: float, feature: float) -> float {
        return 1.0 / (1.0 + (w * feature));
    }

    // If w * feature is 1.0, that doubles the score. 
    get_penalty_multiplier :: inline (w: float, feature: float) -> float {
        return 1.0 + (w * feature);
    }

    // The total number of exits is the "main" heuristic, in that it is the most obvious measure of game state,
    // and goes to 0 when you win.
    score_f: float = cast(float) f_total_open_exits;
    
    // Apply bonuses
    score_f *= get_bonus_multiplier(params.w_merge_opportunities, cast(float)f_merge_opportunities);
    score_f *= get_bonus_multiplier(params.w_corner_openings, cast(float)f_corner_openings);
    score_f *= get_bonus_multiplier(params.w_finisher_cards, cast(float)f_finisher_cards_in_hand);
    score_f *= get_bonus_multiplier(params.w_two_exit_cards, cast(float)f_two_exit_cards_in_hand);

    // Apply penalties
    score_f *= get_penalty_multiplier(params.w_u_shaped_holes, cast(float)f_u_shaped_holes);
    score_f *= get_penalty_multiplier(params.w_exits_in_hand, cast(float)f_exits_in_hand);

    return score_f, local_games_scored;
}

score_move :: (game: *Game, move: Move) -> (score: float, games_scored: s64) {

    // Since the score after the move depends on the cards in hand, we average several realizations of the move,
    // with different possible values of unknown cards.
    score_total: float = 0;
    games_scored_total: s64 = 0;
    
    next_game := copy_game(game);
    
    pristine := backup_unseen_state(next_game);
    defer free_unseen_state(*pristine);

    for 1..params.realizations {
        // Restore pristine deck and hands
        restore_unseen_state(next_game, *pristine);
        
        rerealize_game(next_game, params.rerealization_mode);
        
        #if TEST_UNDO {
            original_game_copy := copy_game(next_game);
        }
        
        record := make_move_and_advance(next_game, move);
        s, gs := score_game(next_game, params.depth);
        undo_move_and_unadvance(next_game, move, record);
        
        #if TEST_UNDO {
            assert(games_are_equal(next_game, original_game_copy), "Undo failed to restore game state in score_move!");
        }
        
        score_total += s;
        games_scored_total += gs;
    }
    return score_total / cast(float) params.realizations, games_scored_total;
}

