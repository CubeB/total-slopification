// The field of what casts shadows, over the map from the view's corner on: a texel is two pixels, or more in a very large view.
const CAST = vec2<f32>(1536.0, 1024.0);
const BEYOND = 256.0;
fn cast_texel() -> f32 {
    let s = (btm_view.size + vec2<f32>(0.0, BEYOND)) / CAST;
    return max(2.0, 2.0 * ceil(max(s.x, s.y) / 2.0));
}
// Two heights in a byte each, for blocks of the view: the highest of what stands there and of what flies, no lower than they are.
const HIGH = 1020.0;
fn as_top(h: f32) -> f32 { return ceil(clamp(h, 0.0, HIGH) / 4.0) / 255.0; }
fn tops_of(c: vec4<f32>) -> vec2<f32> { return round(c.gb * 255.0) * 4.0; }
fn cast_reach() -> vec2<f32> { return btm_view.size + vec2<f32>(0.0, BEYOND); }
