// A place in the pictures of the waves, which are drawn in a part of them.
fn in_waves(at: vec2<f32>) -> vec2<f32> { return clamp(at / waves_wide(), vec2<f32>(0.5), btm_view.size / waves_wide() - 0.5); }
