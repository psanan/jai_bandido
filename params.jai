#import "Basic";
#import "String";
Reflection :: #import "Reflection";

/*
All parameters required to reproduce a game or series of games.

Does not include debugging, or optimization, or I/O options.
*/

Params :: struct {
    // Initial RNG seed. Game 1 uses this seed directly and subsequent games in an
    // autoplay batch draw their game seeds deterministically from a dedicated RNG
    // seeded with this value.
    // 0 means "choose a fresh seed": at startup, it is replaced with a real
    // time-based seed, so the params actually used are always reproducible.
    seed                  : u64 = 0;

    num_players           : int = 3;

    // Set to START_5 or START_6 to correspond to the two starting
    // cards in the physical game.
    start_card            : CardType = .START_6;

    // Analysis parameters
    depth                 : int = 4;
    branches              : int = 2;
    realizations          : int = 400;
    rerealization_mode    : RerealizationMode = .RANDOMIZE_SOME_CARDS;
    // rerealization_mode    : RerealizationMode = .RANDOMIZE_OPPONENTS_HAND;
    // rerealization_mode    : RerealizationMode = .INVARIANT_OPPONENTS_HAND;

    // Bonus weights (decreases score)
    w_merge_opportunities : float = 0.214481;
    w_corner_openings     : float = 0.02623;
    w_finisher_cards      : float = 0.389665;
    w_two_exit_cards      : float = 0.22042;

    // Penalty weights (increases score)
    w_exits_in_hand       : float = 0.134246;
    w_u_shaped_holes      : float = 0.31274;

    // Terminal loss score (large penalty to avoid unwinnable/lost paths)
    loss_score            : float = 10000.0;
}

// TODO: remove PARAMS and initialize params directly. It's kept only because
// tests/regression.jai builds its variants by patching this line.
PARAMS :: Params.{};

// The parameters actually used to play. Initialized from PARAMS, then at startup
// possibly overridden from the command line and given a real seed (see resolve_params()).
// Must not change once games start, as worker threads read it concurrently.
params: Params = PARAMS;

serialize_params :: (p: Params) -> string {
    builder: String_Builder;
    builder.allocator = temp;
    info := type_info(Params);
    for member, idx: info.members {
        if idx > 0 append(*builder, " ");
        any: Any;
        any.type = member.type;
        any.value_pointer = (cast(*u8) *p) + member.offset_in_bytes;
        print_to_builder(*builder, "%=%", member.name, any);
    }
    return builder_to_string(*builder,, allocator=temp);
}

deserialize_params :: (str: string, base: Params = .{}) -> (Params, bool) {
    result := base;
    info := type_info(Params);
    remainder := trim(str);
    if remainder.count == 0 return result, false;

    parsed_any := false;
    while remainder.count > 0 {
        remainder = trim_left(remainder);
        if remainder.count == 0 || remainder[0] == #char "#" break;

        token := remainder;
        for i: 0..remainder.count-1 {
            if remainder[i] == #char " " || remainder[i] == #char "\t" {
                token = slice(remainder, 0, i);
                break;
            }
        }
        advance(*remainder, token.count);

        eq_found, key, val_str := split_from_left(token, #char "=");
        if !eq_found || key.count == 0 || val_str.count == 0 {
            log_error("Invalid parameter token '%' (expected key=value).", token);
            return result, false;
        }

        member := Reflection.get_struct_field_info(info, key);
        if !member {
            log_error("Unknown parameter '%'.", key);
            return result, false;
        }

        slot := (cast(*u8) *result) + member.offset_in_bytes;
        if member.type.type == .INTEGER {
            tii := cast(*Type_Info_Integer) member.type;
            if !tii.signed {
                v, ok, rem := string_to_int(val_str, T = u64);
                if !ok || rem.count > 0 || !Reflection.range_check_and_store(v, tii, slot) {
                    log_error("Failed to parse unsigned integer '%' for parameter '%'.", val_str, key);
                    return result, false;
                }
                parsed_any = true;
                continue;
            }
        }

        any: Any;
        any.type = member.type;
        any.value_pointer = slot;
        val_copy := val_str;
        if !Reflection.set_value_from_string(any, *val_copy) || val_copy.count > 0 {
            log_error("Failed to parse value '%' for parameter '%'.", val_str, key);
            return result, false;
        }
        parsed_any = true;
    }

    return result, parsed_any;
}

