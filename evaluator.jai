#import "Basic";
#import "Math";
#import "Pool";
#import "Random";
#import "Thread";

Work :: struct {
    game: *Game;
    move: Move;
    score: float;
    games_scored: s64;
    seed: u64;
}

score_worker :: (thread: *Thread) -> s64 {
    work := cast(*Work) thread.data;

    // Everything this worker allocates goes into this pool, which is only released when the worker finishes,
    // so memory use is high (~1-2 GB). If desired, you could scope allocations
    // per realization to reduce it.
    local_pool: Pool;
    set_allocators(*local_pool);
    
    context.allocator.proc = pool_allocator_proc;
    context.allocator.data = *local_pool;
    
    random_seed(work.seed);
    
    work.score, work.games_scored = score_move(work.game, work.move);
    
    release(*local_pool);
    reset_temporary_storage(); // Clean up thread-local temp storage
    return 0;
}

EvaluationResult :: struct {
    best_index: int;
    candidate_scores: [..] float;
    games_scored: s64;
    duration_seconds: float64;
}

evaluate_moves :: (game: *Game, valid_moves: [] Move) -> EvaluationResult {
    result: EvaluationResult;
    result.best_index = 0;

    if valid_moves.count == 0 return result;

    start_time := current_time_monotonic();

    seed := random_get();

    // COMPILER BUG (?): Give the workers no temporary storage (they don't use it), because thread_deinit
    // leaks the default storage that thread_init allocates. See bug.jai.
    no_temporary_storage: Temporary_Storage;

    // One thread per move
    threads: [..] *Thread;
    works: [..] *Work;
    for move: valid_moves {
        work := New(Work);
        work.game = game;
        work.move = move;
        // Seed all workers with the same seed
        // Previously, I tried work.seed = seed + move.packed;
        // but this actually seems worse as you would want
        // each move to be evaluated against the same set of realizations,
        // as the objective is to compare them.
        work.seed = seed;
        
        thread := New(Thread);
        thread_init(thread, score_worker, starting_storage = *no_temporary_storage);
        thread.data = work;
        thread_start(thread);
        
        array_add(*threads, thread);
        array_add(*works, work);
    }
    
    for thread: threads {
        thread_is_done(thread, -1);
    }
    
    best_score := FLOAT32_INFINITY;
    for work, idx: works {
        score := work.score;
        result.games_scored += work.games_scored;
        if is_better_move(score, work.move, best_score, works[result.best_index].move) {
            best_score = score;
            result.best_index = idx;
        }

        array_add(*result.candidate_scores, score);
    }

    for thread: threads {
        thread_deinit(thread);
        free(thread);
    }
    array_free(threads);

    for work: works {
        free(work);
    }
    array_free(works);

    end_time := current_time_monotonic();
    result.duration_seconds = to_float64_seconds(end_time - start_time);

    print("Evaluated % moves in % seconds (scored % total games)\n", valid_moves.count, result.duration_seconds, result.games_scored);

    return result;
}
