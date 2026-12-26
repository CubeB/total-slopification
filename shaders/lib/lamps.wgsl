// The strongest lights, in the last values: place and height and radius, then the colour.
fn lamps() -> i32 { return i32(btm_data(0).w); }

struct Lamp { at: vec2<f32>, h: f32, radius: f32, rgb: vec3<f32> }

fn lamp(i: i32) -> Lamp {
    let first = btm_count() - 2 * lamps();
    let a = btm_data(first + i * 2);
    return Lamp(a.xy, a.z, a.w, btm_data(first + i * 2 + 1).rgb);
}
