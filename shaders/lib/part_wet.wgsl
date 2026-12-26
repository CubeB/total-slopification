// Shapes are the parts of the view that have water or its coast, which are the last values of what is sent: `part()` of what is drawn on, which has
// room for more, by how fine the step is to be in this frame. `step_at` gives the four numbers of a place.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let area = btm_data(btm_count() - btm_shapes() + shape);
    return BtmCorner((area.xy + (side(corner) * 0.5 + 0.5) * area.zw) * part(), vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return step_at(p.at / part()); }
