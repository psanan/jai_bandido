#import "Basic";
#import "Compiler";

OPTIMIZE :: true;

#run build();

build :: () {
    // This file is only for coordination, not to generate code directly
    set_build_options_dc(.{do_output = false});

    w := compiler_create_workspace("Main Program");
    options := get_build_options(w);
    copy_commonly_propagated_fields(get_build_options(), *options);
    options.output_executable_name = "runme";
    if OPTIMIZE {
        set_optimization(*options, .VERY_OPTIMIZED);
    }
    set_build_options(options, w);

    add_build_file("game.jai", w);
    add_build_file("game_draw.jai", w);
    add_build_file("analysis.jai", w);
    add_build_file("params.jai", w);
    add_build_file("input.jai", w);
    add_build_file("interactive.jai", w);
    add_build_file("losses.jai", w);
    add_build_file("evaluator.jai", w);
    add_build_file("main.jai", w);
}