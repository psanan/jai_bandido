// Main logic and general globals
// See first.jai for compilation options, including optimization

#import "Basic"()(MEMORY_DEBUGGER = USE_MEMORY_DEBUGGER);
#import "Command_Line";
#import "Math";
#import "Random";
#import "Sort";

USE_MEMORY_DEBUGGER :: false;

// Set to true to record losses to LOSSES_FILE
RECORD_LOSSES :: true;

// Debugging option
TEST_UNDO :: false;

Args :: struct {
    autoplay: bool;        @"?Run game in autoplay mode automatically without interactive input."
    games:    int = 1000;  @"?Number of games to play in autoplay mode."
    params:   string;      @"?Serialized params (e.g. a line from losses.txt), merged onto the compiled defaults. seed=0 means choose a fresh seed."
}

args: Args;

AutoplayStats :: struct {
    total_games_played := 0;
    total_games_won := 0;
    total_moves_in_won_games := 0;
    autoplay_start_time: Apollo_Time;
}

main :: () {
    success, args_ := parse_arguments(Args);
    if !success {
        exit(1);
    }
    args = args_;

    resolve_params();

    num_games := ifx args.autoplay then args.games else 1;
    play_games_batch(num_games);

    free(args.params);
    reset_temporary_storage();

    #if USE_MEMORY_DEBUGGER {
        // Print a memory report. Note that you can also easily wrap other allocators if you want
        // to add your own custom memory tracking information.
        print("[Memory report]\n");
        report_memory_leaks();
    }
}

// Set the global params to what will actually be played: 
// * -params override,
// * replace seed=0, either with a random seed, or (interactive only) from a losses file if one exists
// Must be called before any games start.
resolve_params :: () {
    if args.params {
        parsed, ok := deserialize_params(args.params, params);
        if !ok {
            log_error("Could not parse -params \"%\".", args.params);
            exit(1);
        }
        params = parsed;
    }

    if !args.autoplay && params.seed == 0 {
        loss_params, found := read_first_loss_from_losses_file();
        if found {
            print("\n>>>\n>>> Found %! Replaying game with seed: %\n", LOSSES_FILE, loss_params.seed);
            expected := params;
            expected.seed = loss_params.seed;
            if serialize_params(loss_params) != serialize_params(expected) {
                print(">>> WARNING: Recorded loss parameters differ from current params!\n");
                print(">>>   Recorded: %\n", serialize_params(loss_params));
                print(">>>   Current:  %\n", serialize_params(expected));
            }
            print("<<<\n\n\n");
            params.seed = loss_params.seed;
        }
    }

    while params.seed == 0 {
        params.seed = current_time_monotonic().low;
    }
}

play_games_batch :: (num_games: int) {
    stats: AutoplayStats;
    stats.autoplay_start_time = current_time_monotonic();

    batch_rng: Random_State;
    random_seed(*batch_rng, params.seed);

    while num_games <= 0 || stats.total_games_played < num_games {
        game_seed := ifx stats.total_games_played == 0 then params.seed else random_get(*batch_rng);

        status, moves_this_game, user_quit := play_single_game(game_seed, stats.total_games_played + 1);
        if user_quit break;

        stats.total_games_played += 1;
        if status == .WIN {
            stats.total_games_won += 1;
            stats.total_moves_in_won_games += moves_this_game;
        }

        if args.autoplay {
            print_autoplay_stats(*stats);
        }
    }
}


play_single_game :: (game_seed: u64, game_number: int = 1) -> (status: GameStatus, moves_played: int, quit: bool) {
    random_seed(game_seed);

    game : *Game = new_game(params.start_card, params.num_players);

    moves_this_game := 0;
    final_status := GameStatus.ONGOING;
    user_quit := false;

    // Main game loop
    while main_loop := true {
        if !args.autoplay {
            print("\n\n ============ New Turn ============ \n");
        }

        // Check game status
        status := get_game_status(game);
        if #complete status == {
            case .ONGOING;
                // Game continues

            case .WIN;
                print("\nGame %: WIN!\n\n", game_number);
                final_status = status;
                break main_loop;

            case .LOSS_IMPOSSIBLE_BOARD;
                print("\nGame %: LOSS (Position unwinnable: open exit adjacent to isolated unoccupied cell).\n\n", game_number);
                #if RECORD_LOSSES record_loss(game_seed, status, game, moves_this_game);
                final_status = status;
                break main_loop;

            case .LOSS_NO_CARDS;
                print("\nGame %: LOSS (Deck empty and no players have cards left).\n\n", game_number);
                #if RECORD_LOSSES record_loss(game_seed, status, game, moves_this_game);
                final_status = status;
                break main_loop;

            case .LOSS_CONSECUTIVE_PASS;
                print("\nGame %: LOSS (Reached % consecutive passes without a playable move).\n\n", game_number, game.consecutive_passes);
                #if RECORD_LOSSES record_loss(game_seed, status, game, moves_this_game);
                final_status = status;
                break main_loop;
        }

        // Iterate over unique cards in hand and active cells and construct valid moves (card, position, orientation)
        valid_moves := find_valid_moves(game);
        defer array_free(valid_moves);

        // Sort so interactive navigation and autoplay output is deterministic.
        quick_sort(valid_moves, compare_moves);

        if valid_moves.count == 0 {
            if !args.autoplay {
                prompt_no_moves(game);
            } else {
                print("Autoplay: No moves available, drawing a new hand. (Consecutive pass %/%)\n", game.consecutive_passes, MAX_CONSECUTIVE_PASSES);
            }

            replace_hand_and_advance(game);
        } else {
            // Heavy, threaded computation for analysis uses per-thread memory pools (see evaluator.jai).
            eval := evaluate_moves(game, valid_moves);
            defer array_free(eval.candidate_scores);

            chosen_index := eval.best_index;

            if !args.autoplay {
                current_score, _ := score_game(game, depth=0);
                chosen_idx, quit := select_move_interactively(game, valid_moves, eval.candidate_scores, eval.best_index, current_score);
                if quit {
                    user_quit = true;
                    break main_loop;
                }
                chosen_index = chosen_idx;
            } else {
                cur_move := valid_moves[chosen_index];
                print("Autoplay: Chose move [%/%] (score est.: %): % at (%, %) facing %\n", chosen_index, valid_moves.count - 1, eval.candidate_scores[chosen_index], cur_move.card, cur_move.i, cur_move.j, cur_move.orientation);
            }

            // Apply the chosen move (updates hand, draws from deck, adds card to board, and advances the player)
            chosen_move := valid_moves[chosen_index];
            make_move_and_advance(game, chosen_move);
        }

        // Reset temporary storage (used for UI twiddles e.g. string printing with tprint)
        reset_temporary_storage();
        moves_this_game += 1;
    }

    deinit_game(game);
    free(game);

    return final_status, moves_this_game, user_quit;
}


print_autoplay_stats :: (using stats: *AutoplayStats) {
    now := current_time_monotonic();
    elapsed := to_float64_seconds(now - autoplay_start_time);
    win_pct := ifx total_games_played > 0 then (cast(float)total_games_won / cast(float)total_games_played) * 100.0 else 0.0;
    time_per_game := ifx total_games_played > 0 then elapsed / cast(float)total_games_played else 0.0;
    avg_moves_per_win := ifx total_games_won > 0 then cast(float)total_moves_in_won_games / cast(float)total_games_won else 0.0;
    print("\n=========================================================\n");
    print("AUTOPLAY STATS:\n");
    print("Games Played: %", total_games_played);
    if args.games > 0 {
        print(" of %\n", args.games);
    } else {
        print("\n");
    }
    print("Games Won:    % (%%)\n", total_games_won, formatFloat(win_pct, width=0, trailing_width=1, zero_removal=.NO), "%");
    if total_games_played > 0 {
        ci_low, ci_high := wilson_interval(total_games_won, total_games_played, WIN_CI_Z);
        print("Win 99\% CI:   [%\%, %\%] (Wilson score interval)\n",
              formatFloat(100.0 * ci_low,  width=0, trailing_width=1, zero_removal=.NO),
              formatFloat(100.0 * ci_high, width=0, trailing_width=1, zero_removal=.NO));
    }
    print("Time elapsed: %s (Avg time/game: %s)\n", formatFloat(elapsed, width=0, trailing_width=1, zero_removal=.NO), formatFloat(time_per_game, width=0, trailing_width=2, zero_removal=.NO));
    if total_games_won > 0 {
        print("Avg moves/win: %\n", formatFloat(avg_moves_per_win, width=0, trailing_width=1, zero_removal=.NO));
    }
    print("Params:\n");
    print(serialize_params(params));
    print("\n");
    print("=========================================================\n\n");
}

// Wilson score interval for the true win probability, given wins out of n games.
// We use this instead of the simpler normal approximation, which is badly wrong near 100%.
// https://en.wikipedia.org/wiki/Binomial_proportion_confidence_interval#Wilson_score_interval
WIN_CI_Z :: 2.5758; // 99% (use 1.96 for 95%)

wilson_interval :: (wins: int, n: int, z: float64) -> (low: float64, high: float64) {
    w  := cast(float64) wins;
    nf := cast(float64) n;
    z2 := z * z;
    center := (w + z2 / 2) / (nf + z2);
    half   := z / (nf + z2) * sqrt(w * (nf - w) / nf + z2 / 4);
    return max(center - half, 0.0), min(center + half, 1.0);
}