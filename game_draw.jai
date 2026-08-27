#import "Basic";
#import "Hash_Table";
#import "Math";

COLOR_RESET        :: "\e[0m";
COLOR_WALL_DEFAULT :: "\e[34m";   // Blue
COLOR_WALL_ACTIVE  :: "\e[36m";   // Cyan
COLOR_WALL_LAST    :: "\e[35m";   // Magenta
COLOR_PATH_DEFAULT :: "\e[33m";   // Yellow
COLOR_EMPTY        :: "\e[37m";   // White

count_active_exits :: (using game: *Game) -> int {
    count := 0;

    check_exit :: (using game: *Game, ni: s16, nj: s16, is_open: bool) -> int {
        if !is_open return 0;
        n_idx: CellIndex = .{i=ni, j=nj};
        if !table_find_pointer(*occupied_cells, n_idx.packed) return 1;
        return 0;
    }

    for _, packed_key: active_cells {
        cell: CellIndex;
        cell.packed = packed_key;
        ct_ptr := table_find_pointer(*occupied_cells, packed_key);
        if !ct_ptr continue;
        ct := ct_ptr.*;

        count += check_exit(game, cell.i - 1, cell.j,     ct.open_left);
        count += check_exit(game, cell.i + 1, cell.j,     ct.open_right);
        count += check_exit(game, cell.i,     cell.j + 1, ct.open_up);
        count += check_exit(game, cell.i,     cell.j - 1, ct.open_down);
    }

    return count;
}

// Uses tprint so you have to remember to free temporary memory!
cell_sub_row_string :: (using cell: CellType, sub_row: int, wall_color := COLOR_WALL_DEFAULT, path_color := COLOR_PATH_DEFAULT) -> string {
    w := tprint("%█%", wall_color, COLOR_RESET);
    p := tprint("%█%", path_color, COLOR_RESET);

    if sub_row == 1 {
        up := ifx open_up then p else w;
        return tprint("%1%2%3", w, up, w);
    } else if sub_row == 2 {
        left   := ifx open_left  then p else w;
        right  := ifx open_right then p else w;
        center := p;
        return tprint("%1%2%3", left, center, right);
    } else if sub_row == 3 {
        down := ifx open_down then p else w;
        return tprint("%1%2%3", w, down, w);
    }

    assert(false, "Invalid sub_row: %", sub_row);
    return "";
}

// Uses tprint so you have to remember to free temporary memory!
empty_cell_sub_row_string :: (sub_row: int, empty_color := COLOR_EMPTY) -> string {
    if ((sub_row == 1) || (sub_row == 3)) return tprint("% | %", empty_color, COLOR_RESET);
    if sub_row == 2                       return tprint("%- -%", empty_color, COLOR_RESET);
    assert(false, "Invalid sub_row: %", sub_row);
    return "";
}

draw_hand :: (cards: [] CardType, wall_color := COLOR_WALL_DEFAULT, path_color := COLOR_PATH_DEFAULT) {
    if cards.count == 0 return;
    for sub_row: 1..3 {
        for card, idx: cards {
            cell1 : CellType = CARD_MAP[card][0];
            cell2 : CellType = CARD_MAP[card][1];
            s1 := cell_sub_row_string(cell1, sub_row, wall_color, path_color);
            s2 := cell_sub_row_string(cell2, sub_row, wall_color, path_color);
            if idx > 0 print("   ");
            print("%%", s1, s2);
        }
        print("\n");
    }
}

draw_current_hand :: (using game : *Game, wall_color := COLOR_WALL_DEFAULT, path_color := COLOR_PATH_DEFAULT) {
    print("Player %'s hand:\n", current_player);
    draw_hand(game.hands[game.current_player], wall_color, path_color);
}

draw_board :: (using game : *Game, last_move: *Move = null, wall_color := COLOR_WALL_DEFAULT, path_color := COLOR_PATH_DEFAULT, empty_color := COLOR_EMPTY, active_wall_color := COLOR_WALL_ACTIVE, last_wall_color := COLOR_WALL_LAST) {
    print("Active cells: %\n", active_cells.count);
    print("Active exits: %\n", count_active_exits(game));
    print("Cards left in deck: %\n", queue_count(*deck));

    lm_i1, lm_j1, lm_i2, lm_j2 : s16 = 0, 0, 0, 0;
    if last_move {
        lm_i1, lm_j1, lm_i2, lm_j2 = get_move_cells(last_move.*);
    }

    x_min, x_max: s16 = 0, 1;
    y_min, y_max: s16 = 0, 0;
    has_bounds := false;

    for occupied_cell, packed: occupied_cells {
        cell_index: CellIndex;
        cell_index.packed = packed;
        i, j := cell_index.i, cell_index.j;

        if last_move {
            if (i == lm_i1 && j == lm_j1) || (i == lm_i2 && j == lm_j2) {
                continue;
            }
        }

        if !has_bounds {
            x_min, x_max = i, i;
            y_min, y_max = j, j;
            has_bounds = true;
        } else {
            if i < x_min x_min = i;
            if i > x_max x_max = i;
            if j < y_min y_min = j;
            if j > y_max y_max = j;
        }
    }

    // Draw the occupied cells, padding x and y ranges
    j : s16 = y_max + 2; // iterate backwards in y so we can draw top-down
    print("\n");
    while j >= y_min - 2 {
        for sub_row : 1..3 {
            for i : (x_min - 2) .. (x_max + 2) {
                cell_index: CellIndex = {i=cast(s16)i, j=j};
                occupied, occupied_cell := table_find(*occupied_cells, cell_index.packed);
                if occupied {
                    is_last_move := false;
                    if last_move {
                        is_last_move = (cast(s16)i == lm_i1 && j == lm_j1) || (cast(s16)i == lm_i2 && j == lm_j2);
                    }
                    active := table_find_pointer(*active_cells, cell_index.packed) != null;
                    cell_wall := ifx is_last_move then last_wall_color else (ifx active then active_wall_color else wall_color);
                    print("%", cell_sub_row_string(occupied_cell, sub_row, cell_wall, path_color));
                } else {
                    print("%", empty_cell_sub_row_string(sub_row, empty_color));
                }
            }
            if sub_row == 2 {
                print(" j=%", j);
            }
            print("\n");
        }
        j -= 1;
    }
    for i : (x_min - 2) .. (x_max + 2) {
        if (i >= 0 && i <= 9) {
            print(" % ", i);
        } else if (i < 0 && i > -10) {
            print("% ", i);
        } else {
            print("...");
        }
    }
    print("\n");

    // The functions above used tprint, so we free memory allocated that way here
    reset_temporary_storage();
}
