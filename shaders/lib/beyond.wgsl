// A glow's picture at a place, as if it went on, dark, where the frame goes on past the view: light spreads out under the panel, and does not
// gather at the view's edge. What is sent is how far the frame goes on past the left, the top, the right and the bottom; where that is 0 the
// frame ends too, and the last pixels stand for what is past them.
fn from_at(at: vec2<f32>, px: vec2<f32>) -> vec3<f32> {
    let past = btm_data(0);
    let low = select(vec2<f32>(1.0), clamp(at / px + 0.5, vec2<f32>(0.0), vec2<f32>(1.0)), past.xy > vec2<f32>(0.0));
    let high = select(vec2<f32>(1.0), clamp((btm_view.size - at) / px + 0.5, vec2<f32>(0.0), vec2<f32>(1.0)), past.zw > vec2<f32>(0.0));
    return btm_picture(R_from, at).rgb * low.x * low.y * high.x * high.y;
}
