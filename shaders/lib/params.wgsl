// What the script asks for in this frame, alike for all steps (lua/04_shaders.lua, `params`).
struct Water { caustics: f32, cell: f32, surf: f32, reach: f32 }
fn water_of() -> Water { let v = btm_data(0); return Water(v.x, v.y, v.z, v.w); }
// how much of the coast is drawn as clear shallows
fn shallows() -> f32 { return btm_data(1).x; }
fn water_drawn() -> bool { return btm_data(1).y != 0.0; }
fn has_map() -> bool { return btm_data(1).z != 0.0; }
// how low the lowest top of what flies is
fn lowest_flying() -> f32 { return btm_data(1).w; }
// strength, softness, whether the sun casts them and the lights do
fn shadow() -> vec4<f32> { return btm_data(2); }
// strength, 1 / levels, lights or not, rings or hot air or not
fn glow() -> vec4<f32> { return btm_data(3); }
// flares, whole pixels, marks, smoke
fn has() -> vec4<f32> { return btm_data(4); }
// how much longer the steps to a light are, whether the water has all of its detail, whether the view shakes (last.wgsl), how crowded with lights
fn work() -> vec4<f32> { return btm_data(5); }
fn grade() -> vec4<f32> { return btm_data(6); }
fn flash() -> vec4<f32> { return btm_data(7); }
// the ways of two winds that are blended; how much of the second, the strength, the time, whether there are gusts
fn winds() -> vec4<f32> { return btm_data(8); }
fn how_windy() -> vec4<f32> { return btm_data(9); }
// stains, wind or gusts, how crowded with rings, the beams that follow
fn also() -> vec4<f32> { return btm_data(10); }
// how many numbers of light and shade there are to a pixel of the world, each way, but no more than the picture has pixels; and how many of the
// world's pixels there are to one of the waves, each way
fn dense() -> f32 { return min(btm_data(11).x, finest()); }
// how many explosions throw light: they come after the beams
fn thrown() -> i32 { return i32(btm_data(11).z); }
fn waves_wide() -> f32 { return max(btm_data(11).y, 1.0 / grid()); }
// the side of the caustics' tile
fn web_wide() -> f32 { return btm_data(11).w; }
const BEAMS = 12;
