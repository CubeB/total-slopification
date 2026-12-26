// The things from the lowest up: the order is a list of its own, which starts at the value that the first one names last.
fn thing_of(shape: i32) -> i32 { return i32(btm_data(i32(btm_data(0).w) + shape / 4)[shape % 4]); }
