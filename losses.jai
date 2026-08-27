#import "Basic";
#import "File";
#import "String";

LOSSES_FILE :: "losses.txt";

record_loss :: (seed: u64, status: GameStatus, game: *Game, turns: int) {
    now := current_time_consensus();
    cal := to_calendar(now, .LOCAL);
    timestamp := calendar_to_iso_string(cal);

    loss_params := params;
    loss_params.seed = seed;
    serialized := serialize_params(loss_params);

    builder: String_Builder;
    builder.allocator = temp;
    print_to_builder(*builder, "turns=% deck=% hands=", turns, queue_count(*game.deck));
    for hand, index: game.hands {
        if index > 0 append(*builder, ",");
        print_to_builder(*builder, "%", hand.count);
    }
    summary := builder_to_string(*builder,, temp);

    line := tprint("# % % %\n%\n", status, summary, timestamp, serialized);

    file, success := file_open(LOSSES_FILE, for_writing=true, keep_existing_content=true, log_errors=false);
    if success {
        defer file_close(*file);
        len, len_ok := file_length(file);
        if len_ok file_set_position(file, len);
        file_write(*file, line);
    }
    print("Recorded loss to %: % (%)\n", LOSSES_FILE, status, timestamp);
}

read_first_loss_from_losses_file :: () -> (loss_params: Params, found: bool) {
    content, success := read_entire_file(LOSSES_FILE, log_errors = false);
    if !success || content.count == 0 return .{}, false;
    defer free(content);

    remainder := content;
    while remainder {
        found, line, next_remainder := split_from_left(remainder, #char "\n");
        trimmed := trim(line);
        if trimmed.count > 0 && trimmed[0] != #char "#" {
            parsed, ok := deserialize_params(trimmed, params);
            if ok return parsed, true;
        }
        if !found break;
        remainder = next_remainder;
    }
    return .{}, false;
}
