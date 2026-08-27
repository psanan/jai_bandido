// Standalone regression test suite for jai_bandido.
//
// Compiles several parameter/flag variants of the main program into tests/.build/
// (without modifying any source files on disk), runs both autoplay batches and
// interactive sessions in an isolated working directory, normalizes wall-clock
// timings/timestamps, and compares outputs against golden files in tests/golden/.
//
// Usage:
//   ./tests/run.sh            # Run all regression tests
//   ./tests/run.sh -update    # Regenerate golden files in tests/golden/

#import "Basic";
#import "Compiler";
#import "File";
#import "File_Utilities";
#import "Process";
#import "String";

BUILD_DIR   :: "tests/.build";
WORKDIR     :: "tests/.build/workdir";
GOLDEN_DIR  :: "tests/golden";

VariantSpec :: struct {
    name                : string;
    params_literal      : string;
    test_undo           : bool = false;
    use_memory_debugger : bool = false;
}

VARIANTS :: VariantSpec.[
    // Variant 1: START_6, 2 players, depth 2, RANDOMIZE_SOME_CARDS, plus TEST_UNDO assertions enabled
    .{
        name           = "v_s6_p2_d2_some_undo",
        params_literal = "Params.{ seed = 42, num_players = 2, start_card = .START_6, depth = 2, branches = 6, realizations = 25, rerealization_mode = .RANDOMIZE_SOME_CARDS }",
        test_undo      = true,
    },
    // Variant 2: START_5, 3 players, depth 1 (early-out path), RANDOMIZE_OPPONENTS_HAND
    .{
        name           = "v_s5_p3_d1_rand_opp",
        params_literal = "Params.{ seed = 101, num_players = 3, start_card = .START_5, depth = 1, branches = 4, realizations = 20, rerealization_mode = .RANDOMIZE_OPPONENTS_HAND }",
    },
    // Variant 3: START_6, 2 players, depth 3, INVARIANT_OPPONENTS_HAND, custom weights, plus memory leak check
    .{
        name                = "v_s6_p2_d3_inv_opp_mem",
        params_literal      = "Params.{ seed = 2024, num_players = 2, start_card = .START_6, depth = 3, branches = 4, realizations = 15, rerealization_mode = .INVARIANT_OPPONENTS_HAND, w_merge_opportunities = 0.5, w_u_shaped_holes = 0.6 }",
        use_memory_debugger = true,
    },
    // Variant 4: START_5, 2 players, depth 0 (base heuristic only), branches = 0 (unbounded), seed = 0 for interactive/losses tests
    .{
        name           = "v_s5_p2_d0_seed0",
        params_literal = "Params.{ seed = 0, num_players = 2, start_card = .START_5, depth = 0, branches = 0, realizations = 10, rerealization_mode = .RANDOMIZE_SOME_CARDS }",
    },
];

#run,stallable {
    set_build_options_dc(.{do_output = false, write_added_strings = false});
    if !run_all_tests() {
        compiler_set_workspace_status(.FAILED);
    }
}

run_all_tests :: () -> bool {
    set_working_directory(tprint("%..", #filepath));

    update_golden := false;
    for arg: get_build_options().compile_time_command_line {
        if arg == "-update" || arg == "--update" {
            update_golden = true;
        }
    }

    make_directory_if_it_does_not_exist(BUILD_DIR, recursive = true);
    make_directory_if_it_does_not_exist(GOLDEN_DIR, recursive = true);

    cwd := get_working_directory();

    print("=== Building % test variants ===\n", VARIANTS.count);
    for spec: VARIANTS {
        print("  [build] % ...\n", spec.name);
        if !build_variant(spec, cwd) {
            log_error("Failed to build variant '%'.", spec.name);
            return false;
        }
    }

    passed := 0;
    failed := 0;

    check_case :: (name: string, actual_raw: string, update_golden: bool, passed: *int, failed: *int) {
        actual := normalize_output(actual_raw);
        golden_path := tprint("%/%.txt", GOLDEN_DIR, name);

        if update_golden {
            ok := write_entire_file(golden_path, actual);
            if ok {
                print("  [updated] %\n", golden_path);
                passed.* += 1;
            } else {
                log_error("Failed to write golden file '%'.", golden_path);
                failed.* += 1;
            }
            return;
        }

        expected, read_ok := read_entire_file(golden_path, log_errors = false);
        if !read_ok {
            log_error("Missing golden file '%'. Run './tests/run.sh -update' to generate it.", golden_path);
            failed.* += 1;
            return;
        }
        defer free(expected);

        if actual == expected {
            print("  [PASS] %\n", name);
            passed.* += 1;
        } else {
            actual_path := tprint("%/%.actual.txt", BUILD_DIR, name);
            write_entire_file(actual_path, actual);
            print("  [FAIL] % (saved actual output to %)\n", name, actual_path);
            report_first_diff(expected, actual);
            failed.* += 1;
        }
    }

    print("\n=== Running regression tests ===\n");

    // 1. Autoplay batch: START_6, 2 players, depth 2, RANDOMIZE_SOME_CARDS, TEST_UNDO=true
    {
        reset_workdir();
        exe := tprint("%/%/%", cwd, BUILD_DIR, "v_s6_p2_d2_some_undo");
        ok, out := run_autoplay(exe, 3, include_losses_file = true);
        if !ok { failed += 1; } else { check_case("autoplay_s6_p2_d2_some_undo", out, update_golden, *passed, *failed); }
    }

    // 2. Autoplay batch: START_5, 3 players, depth 1, RANDOMIZE_OPPONENTS_HAND
    {
        reset_workdir();
        exe := tprint("%/%/%", cwd, BUILD_DIR, "v_s5_p3_d1_rand_opp");
        ok, out := run_autoplay(exe, 3, include_losses_file = true);
        if !ok { failed += 1; } else { check_case("autoplay_s5_p3_d1_rand_opp", out, update_golden, *passed, *failed); }
    }

    // 3. Autoplay batch: START_6, 2 players, depth 3, INVARIANT_OPPONENTS_HAND, custom weights, memory leak check
    {
        reset_workdir();
        exe := tprint("%/%/%", cwd, BUILD_DIR, "v_s6_p2_d3_inv_opp_mem");
        ok, out := run_autoplay(exe, 2, include_losses_file = false);
        if !ok { failed += 1; } else { check_case("autoplay_s6_p2_d3_inv_opp_mem", out, update_golden, *passed, *failed); }
    }

    // 4. Interactive navigation & board rendering (seed fixed via v_s6_p2_d2_some_undo)
    //    Tests 'd', 'a', 't', right-arrow escape sequence, Enter (2 moves), and 'q' to quit.
    {
        reset_workdir();
        exe := tprint("%/%/%", cwd, BUILD_DIR, "v_s6_p2_d2_some_undo");
        keys :: string.["d", "a", "t", "\e[C", "\n", "d", "\n", "q"];
        ok, out := run_interactive(exe, keys);
        if !ok { failed += 1; } else { check_case("interactive_navigation_and_play", out, update_golden, *passed, *failed); }
    }

    // 5. Interactive replay from losses.txt when recorded parameters MATCH compiled PARAMS (no warning)
    {
        reset_workdir();
        matching_loss := "# LOSS_NO_CARDS 2026-10-31T12:00:00.000\nseed=777 num_players=2 start_card=START_5 depth=0 branches=0 realizations=10 rerealization_mode=RANDOMIZE_SOME_CARDS w_merge_opportunities=0.214481 w_corner_openings=0.02623 w_finisher_cards=0.389665 w_two_exit_cards=0.22042 w_exits_in_hand=0.134246 w_u_shaped_holes=0.31274 loss_score=10000\n";
        write_entire_file(tprint("%/losses.txt", WORKDIR), matching_loss);
        exe := tprint("%/%/%", cwd, BUILD_DIR, "v_s5_p2_d0_seed0");
        keys :: string.["\n", "q"];
        ok, out := run_interactive(exe, keys);
        if !ok { failed += 1; } else { check_case("interactive_loss_replay_matching", out, update_golden, *passed, *failed); }
    }

    // 6. Interactive replay from losses.txt when recorded parameters DIFFER from compiled PARAMS (prints warning)
    {
        reset_workdir();
        mismatched_loss := "# LOSS_IMPOSSIBLE_BOARD 2026-10-31T12:00:00.000\nseed=777 num_players=2 start_card=START_6 depth=3 branches=8 realizations=200 rerealization_mode=RANDOMIZE_SOME_CARDS w_merge_opportunities=0.214481 w_corner_openings=0.02623 w_finisher_cards=0.389665 w_two_exit_cards=0.22042 w_exits_in_hand=0.134246 w_u_shaped_holes=0.31274 loss_score=10000\n";
        write_entire_file(tprint("%/losses.txt", WORKDIR), mismatched_loss);
        exe := tprint("%/%/%", cwd, BUILD_DIR, "v_s5_p2_d0_seed0");
        keys :: string.["q"];
        ok, out := run_interactive(exe, keys);
        if !ok { failed += 1; } else { check_case("interactive_loss_replay_mismatch_warning", out, update_golden, *passed, *failed); }
    }

    if file_exists(WORKDIR) delete_directory(WORKDIR);

    print("\n=== Summary: % passed, % failed ===\n", passed, failed);
    if failed > 0 {
        print("(If output differences are expected, run './tests/run.sh -update' to update golden files.)\n");
    }
    return failed == 0;
}

reset_workdir :: () {
    if file_exists(WORKDIR) delete_directory(WORKDIR);
    make_directory_if_it_does_not_exist(WORKDIR, recursive = true);
}

build_variant :: (spec: VariantSpec, root_dir: string) -> bool {
    params_src, ok1 := read_entire_file(tprint("%/params.jai", root_dir));
    if !ok1 return false;
    defer free(params_src);

    main_src, ok2 := read_entire_file(tprint("%/main.jai", root_dir));
    if !ok2 return false;
    defer free(main_src);

    patched_params, p_ok := replace_declaration_line(params_src, "PARAMS ::", tprint("PARAMS :: %;", spec.params_literal));
    if !p_ok {
        log_error("Could not locate 'PARAMS ::' declaration in params.jai");
        return false;
    }

    patched_main := copy_string(main_src);
    defer free(patched_main);

    if spec.test_undo {
        next_main, u_ok := replace_declaration_line(patched_main, "TEST_UNDO ::", "TEST_UNDO :: true;");
        if !u_ok {
            log_error("Could not locate 'TEST_UNDO ::' in main.jai");
            return false;
        }
        free(patched_main);
        patched_main = next_main;
    }

    if spec.use_memory_debugger {
        next_main, m_ok := replace_declaration_line(patched_main, "USE_MEMORY_DEBUGGER ::", "USE_MEMORY_DEBUGGER :: true;");
        if !m_ok {
            log_error("Could not locate 'USE_MEMORY_DEBUGGER ::' in main.jai");
            return false;
        }
        free(patched_main);
        patched_main = next_main;
    }

    abs_build_dir := tprint("%/%", root_dir, BUILD_DIR);

    w := compiler_create_workspace(spec.name);
    options := get_build_options(w);
    copy_commonly_propagated_fields(get_build_options(), *options);
    options.output_type            = .EXECUTABLE;
    options.output_executable_name = spec.name;
    options.output_path            = abs_build_dir;
    options.intermediate_path      = abs_build_dir;
    options.write_added_strings    = false;
    options.text_output_flags      = 0;
    set_optimization(*options, .VERY_OPTIMIZED);
    set_build_options(options, w);

    compiler_begin_intercept(w);

    add_build_file(tprint("%/game.jai", root_dir), w);
    add_build_file(tprint("%/game_draw.jai", root_dir), w);
    add_build_file(tprint("%/analysis.jai", root_dir), w);
    add_build_string(patched_params, w);
    add_build_file(tprint("%/input.jai", root_dir), w);
    add_build_file(tprint("%/interactive.jai", root_dir), w);
    add_build_file(tprint("%/losses.jai", root_dir), w);
    add_build_file(tprint("%/evaluator.jai", root_dir), w);
    add_build_string(patched_main, w);

    free(patched_params);

    compile_ok := false;
    while true {
        message := compiler_wait_for_message();
        if !message break;
        if message.workspace != w continue;
        if message.kind == .COMPLETE {
            complete := cast(*Message_Complete) message;
            compile_ok = (complete.error_code == .NONE);
            break;
        }
    }

    compiler_end_intercept(w);
    return compile_ok;
}

// Replaces a single statement starting with `prefix` up through its terminating `;`.
replace_declaration_line :: (src: string, prefix: string, replacement: string) -> (string, bool) {
    start := find_index_from_left(src, prefix);
    if start < 0 return "", false;

    after := slice(src, start, src.count - start);
    semi_rel := find_index_from_left(after, #char ";");
    if semi_rel < 0 return "", false;

    before_str := slice(src, 0, start);
    rest_start := start + semi_rel + 1;
    after_str  := slice(src, rest_start, src.count - rest_start);

    builder: String_Builder;
    append(*builder, before_str);
    append(*builder, replacement);
    append(*builder, after_str);
    return builder_to_string(*builder), true;
}

run_autoplay :: (exe_path: string, games: int, include_losses_file: bool) -> (bool, string) {
    res, out_str, err_str, timed_out := run_command(
        exe_path, "-autoplay", "-games", tprint("%", games),
        working_directory = WORKDIR,
        capture_and_return_output = true,
        timeout_ms = 30_000
    );
    defer free(out_str);
    defer free(err_str);

    if timed_out || res.type != .EXITED || res.exit_code != 0 {
        log_error("Autoplay command '%' failed (type=%, exit_code=%, timed_out=%)\nstderr:\n%", exe_path, res.type, res.exit_code, timed_out, err_str);
        return false, "";
    }

    builder: String_Builder;
    append(*builder, out_str);
    if err_str.count > 0 {
        append(*builder, "\n--- STDERR ---\n");
        append(*builder, err_str);
    }

    if include_losses_file {
        losses_content, has_losses := read_entire_file(tprint("%/losses.txt", WORKDIR), log_errors = false);
        if has_losses {
            defer free(losses_content);
            append(*builder, "\n--- LOSSES.TXT ---\n");
            append(*builder, losses_content);
        }
    }

    return true, builder_to_string(*builder,, allocator = temp);
}

run_interactive :: (exe_path: string, keystrokes: [] string) -> (bool, string) {
    process: Process;
    if !create_process(*process, exe_path, working_directory = WORKDIR, capture_and_return_output = true) {
        log_error("Failed to launch interactive process '%'.", exe_path);
        return false, "";
    }
    defer deinit(*process);

    out_builder: String_Builder;
    err_builder: String_Builder;
    defer free_buffers(*out_builder);
    defer free_buffers(*err_builder);

    out_buf: [4096] u8;
    err_buf: [4096] u8;

    key_idx := 0;
    prompts_handled := 0;
    start_time := current_time_monotonic();
    TIMEOUT_MS :: 20_000;

    while !(process.output.eof && process.error.eof) {
        elapsed_ms := to_milliseconds(current_time_monotonic() - start_time);
        if elapsed_ms >= TIMEOUT_MS {
            log_error("Interactive test timed out after % ms (sent %/% keys).", TIMEOUT_MS, key_idx, keystrokes.count);
            kill_process(*process);
            return false, "";
        }

        ok, out_bytes, err_bytes := read_from_process(*process, out_buf, err_buf, 100);
        if !ok {
            kill_process(*process);
            return false, "";
        }

        if out_bytes > 0 append(*out_builder, to_string(out_buf.data, out_bytes));
        if err_bytes > 0 append(*err_builder, to_string(err_buf.data, err_bytes));

        if out_bytes > 0 && key_idx < keystrokes.count {
            accumulated := builder_to_string(*out_builder, do_reset = false,, allocator = temp);
            prompt_count := count_prompts(accumulated);
            if prompt_count > prompts_handled {
                prompts_handled = prompt_count;
                key := keystrokes[key_idx];
                key_idx += 1;
                w_ok, written := write_to_process(*process, cast([] u8) key);
                if !w_ok || written != key.count {
                    log_error("Failed to write keystroke % to interactive process.", key_idx);
                    kill_process(*process);
                    return false, "";
                }
            }
        }
    }

    proc_ok, proc_res := get_process_result(*process, 5_000);
    if !proc_ok || proc_res.type != .EXITED || proc_res.exit_code != 0 {
        log_error("Interactive process exited abnormally (ok=%, type=%, code=%).", proc_ok, proc_res.type, proc_res.exit_code);
        return false, "";
    }

    out_final := builder_to_string(*out_builder,, allocator = temp);
    err_final := builder_to_string(*err_builder,, allocator = temp);
    if err_final.count > 0 {
        return true, tprint("%\n--- STDERR ---\n%", out_final, err_final);
    }
    return true, out_final;
}

count_prompts :: (s: string) -> int {
    count := 0;
    rem := s;
    while true {
        idx1 := find_index_from_left(rem, "accept: ");
        idx2 := find_index_from_left(rem, "continue: ");
        next := -1;
        step := 0;
        if idx1 >= 0 && (idx2 < 0 || idx1 < idx2) {
            next = idx1;
            step = "accept: ".count;
        } else if idx2 >= 0 {
            next = idx2;
            step = "continue: ".count;
        }
        if next < 0 break;
        count += 1;
        advance(*rem, next + step);
    }
    return count;
}

// Strips wall-clock durations and ISO timestamps so outputs are deterministic across runs.
normalize_output :: (raw: string) -> string {
    builder: String_Builder;
    rem := raw;
    first_line := true;

    while true {
        found_nl, line, next_rem := split_from_left(rem, #char "\n");
        if line.count > 0 && line[line.count - 1] == #char "\r" {
            line.count -= 1;
        }

        if !first_line append(*builder, "\n");
        first_line = false;

        append(*builder, normalize_line(line));

        if !found_nl break;
        rem = next_rem;
    }

    return builder_to_string(*builder,, allocator = temp);
}

normalize_line :: (line: string) -> string {
    // 1. "Evaluated N moves in 0.0123 seconds (scored M total games)"
    if begins_with(line, "Evaluated ") {
        in_idx := find_index_from_left(line, " moves in ");
        sec_idx := find_index_from_left(line, " seconds ");
        if in_idx >= 0 && sec_idx > in_idx {
            prefix := slice(line, 0, in_idx + " moves in ".count);
            suffix := slice(line, sec_idx, line.count - sec_idx);
            return tprint("%<TIME>%", prefix, suffix);
        }
    }

    // 2. "Time elapsed: 4.0s (Avg time/game: 3.96s)"
    if begins_with(line, "Time elapsed: ") {
        return "Time elapsed: <TIME>";
    }

    // 3. "Recorded loss to losses.txt: LOSS_... (2026-...)"
    if begins_with(line, "Recorded loss to ") {
        paren_idx := find_index_from_right(line, #char "(");
        if paren_idx >= 0 {
            prefix := slice(line, 0, paren_idx);
            return tprint("%(<TIMESTAMP>)", prefix);
        }
    }

    // 4. "# LOSS_... 2026-..." inside losses.txt
    if begins_with(line, "# LOSS_") {
        sp_idx := find_index_from_right(line, #char " ");
        if sp_idx > 2 {
            prefix := slice(line, 0, sp_idx);
            return tprint("% <TIMESTAMP>", prefix);
        }
    }

    return line;
}

report_first_diff :: (expected: string, actual: string) {
    rem_e := expected;
    rem_a := actual;
    line_num := 1;

    while true {
        fe, le, ne := split_from_left(rem_e, #char "\n");
        fa, la, na := split_from_left(rem_a, #char "\n");

        if le != la {
            print("    First difference at line %:\n", line_num);
            print("      expected: %\n", le);
            print("      actual:   %\n", la);
            return;
        }

        if !fe && !fa break;
        if fe != fa {
            print("    Line count differs at line %.\n", line_num + 1);
            return;
        }

        rem_e = ne;
        rem_a = na;
        line_num += 1;
    }
}
