// How many cells of the ground a texel of its picture is: one, or some in a very large map.
const RELIEF = 1024.0;
fn relief_cells() -> f32 { let s = btm_map_size() / 16.0; return ceil(max(s.x, s.y) / RELIEF); }
