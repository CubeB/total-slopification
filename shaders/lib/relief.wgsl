// The ground's height, the mean of those around, and the sun past the hills.
fn relief(xz: vec2<f32>) -> vec3<f32> {
    let n = relief_cells();
    let size = floor(btm_map_size() / 16.0 / n);
    return btm_picture(R_relief, clamp((xz + btm_view.camera) / 16.0 / n + 0.5, vec2<f32>(0.5), size - 0.5)).rgb;
}
