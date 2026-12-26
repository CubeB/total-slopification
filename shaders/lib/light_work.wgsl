// The lights' own numbers of the frame, the last two of their list: how many numbers of light there are to a pixel of the world, each way, how
// low the lowest top of what flies is, and the highest of what stands and of what flies; the shadows' strength and softness, and how much longer the steps are.
fn dense() -> f32 { return min(btm_data(btm_count() - 2).x, btm_view.scale); }
fn shadow_strong() -> f32 { return btm_data(btm_count() - 1).x; }
fn shadow_soft() -> f32 { return btm_data(btm_count() - 1).y; }
fn lowest_flying() -> f32 { return btm_data(btm_count() - 2).y; }
fn tops() -> vec2<f32> { return btm_data(btm_count() - 2).zw; }
fn work() -> vec4<f32> { let v = btm_data(btm_count() - 1); return vec4<f32>(v.z, 1.0, 0.0, 0.0); }
