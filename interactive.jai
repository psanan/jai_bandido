#import "Basic";

// Displays the no-moves notification and waits for confirmation
prompt_no_moves :: (game: *Game) {
    draw_current_hand(game);
    draw_board(game); // No last_move provided, so nothing is highlighted

    print("\nYou have no moves and must draw a new hand! (Consecutive pass %/%)\nPress [Enter] to continue: ", game.consecutive_passes, MAX_CONSECUTIVE_PASSES);
    wait_for_enter();
    print("\n");
}

// Prompts the user to interactively inspect candidate moves and choose one.
select_move_interactively :: (
    game: *Game,
    valid_moves: [] Move,
    candidate_scores: [] float,
    best_index: int,
    current_score: float
) -> (chosen_index: int, quit: bool) {
    // To draw a candidate board, we make the move on a scratch copy of the game, draw, and undo.
    scratch_game := copy_game(game);
    defer {
        deinit_game(scratch_game);
        free(scratch_game);
    }

    candidate_index := best_index;
    while true {
        cur_move := valid_moves[candidate_index];

        // Draw the current / "real" hand
        draw_current_hand(game);

        // Draw the *candidate* board with the highlighted last move
        #if TEST_UNDO {
            original_game_copy := copy_game(scratch_game);
        }
        record := make_move_and_advance(scratch_game, cur_move);
        draw_board(scratch_game, *cur_move);
        undo_move_and_unadvance(scratch_game, cur_move, record);
        #if TEST_UNDO {
            assert(games_are_equal(scratch_game, original_game_copy), "Undo failed to restore game state after drawing a candidate move!");
            deinit_game(original_game_copy);
            free(original_game_copy);
        }

        print("Current score: %, Minimum candidate score: %\n", current_score, candidate_scores[best_index]);
        print("Candidate move [%/%] (score est.: %): % at (%, %) facing %\n", candidate_index, valid_moves.count - 1, candidate_scores[candidate_index], cur_move.card, cur_move.i, cur_move.j, cur_move.orientation);
        print("Controls: [a/d or left/right] prev/next move, [t or tab] next card, [q/ESC] to give up, [Enter] accept: ");

        key := read_key();
        if key == {
            case .ENTER;
                print("\n");
                return candidate_index, false;

            case .RIGHT; #through;
            case .D;
                // Next move with same card
                for step: 1..valid_moves.count-1 {
                    idx := (candidate_index + step) % valid_moves.count;
                    m := valid_moves[idx];
                    if m.card == cur_move.card {
                        candidate_index = idx;
                        break;
                    }
                }

            case .LEFT; #through;
            case .A;
                // Previous move with same card
                for step: 1..valid_moves.count-1 {
                    idx := (candidate_index - step + valid_moves.count) % valid_moves.count;
                    m := valid_moves[idx];
                    if m.card == cur_move.card {
                        candidate_index = idx;
                        break;
                    }
                }

            case .TAB; #through;
            case .T;
                // Next move with a different card
                for step: 1..valid_moves.count-1 {
                    idx := (candidate_index + step) % valid_moves.count;
                    m := valid_moves[idx];
                    if m.card != cur_move.card {
                        candidate_index = idx;
                        break;
                    }
                }

            case .Q; #through;
            case .ESCAPE;
                print("\n\nYou quit!\n");
                return candidate_index, true;
        }
    }
    return candidate_index, false;
}
