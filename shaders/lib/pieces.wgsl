// The last value of the list of things: where places are looked at for flying pieces, how far these are from each other, and how many a row has.
fn things() -> i32 { return (btm_count() - 1) / 2; }
fn pieces_from() -> vec4<f32> { return btm_data(btm_count() - 1); }

// The piece that shows at one of these places: where it is on the map from the view's corner, its height, and 1 when it flies, 2 when it is at
// the ground; 0 when there is none. Of its height a little is its own.
fn piece_at(i: i32) -> vec4<f32> {
    let from_ = pieces_from();
    let columns = max(i32(from_.w), 1);
    let at = from_.xy + (vec2<f32>(f32(i % columns), f32(i / columns)) + 0.5) * from_.z;
    if (btm_kind(at) != BTM_WRECK) { return vec4<f32>(0.0); }
    let h = btm_height(at);
    let place = vec2<f32>(at.x, at.y + h * 0.5);
    let ground = max(btm_map_height(place + btm_view.camera), btm_view.sea);
    return vec4<f32>(place, h, select(2.0, 1.0, h - 6.0 > ground + 14.0));
}
