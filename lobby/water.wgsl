const R_tags: i32 = 0;
const R_around: i32 = 1;
const R_shore: i32 = 2;
const R_noise: i32 = 3;
const R_caustics: i32 = 4;
const R_waves: i32 = 5;
const R_beach: i32 = 6;
const R_sea: i32 = 7;

// Places and sizes are in pixels of the world, from the view's corner. The pictures of what the view shows are finer: `fine()` of their pixels to
// one of the world's, each way, as on the screen, but no more than MOST_FINE; whole numbers are such pixels.
const TAU = 6.2831853;
const MOST_FINE = 4.0;

fn detail() -> f32 { return min(btm_view.scale, MOST_FINE); }
fn fine() -> i32 { return i32(detail()); }

fn px(at: vec2<f32>) -> vec2<i32> { return vec2<i32>(floor(at * detail())); }

fn mid(p: vec2<i32>) -> vec2<f32> { return (vec2<f32>(p) + 0.5) / detail(); }

// These pictures are as large as the view on the screen, and a part of them is drawn: a place there is this many times the world's.
fn on_view() -> f32 { return detail() / btm_view.scale; }

// The pixel of the map's picture at a place.
fn map_at(at: vec2<f32>) -> vec2<f32> { return btm_view.camera + at; }

fn held_in(at: vec2<f32>) -> vec2<f32> { return clamp(at, vec2<f32>(0.5), btm_view.size - 0.5); }

// Some pictures have the same size in every view, so that a large one doesn't take the adapter's memory: these are drawn in a part of it. How many
// of their pixels there are to one of the world's, each way: a whole number of them, or a whole number of the world's to one.
fn fit(room: vec2<f32>) -> f32 {
    let n = min(room.x / btm_view.size.x, room.y / btm_view.size.y);
    return select(1.0 / ceil(1.0 / n), floor(n), n >= 1.0);
}
// For the water's height and waves and for what bends the picture: one to one, but in a view of more than 2048 by 1152.
fn grid() -> f32 { return min(fit(vec2<f32>(2048.0, 1152.0)), 1.0); }
fn on_grid(at: vec2<f32>) -> vec2<f32> { return clamp(at * grid(), vec2<f32>(0.5), btm_view.size * grid() - 0.5); }
// The most for light and shade, and for the marks: as fine as the view's pictures.
fn finest() -> f32 { return min(fit(vec2<f32>(3840.0, 2160.0)), detail()); }

// The corners of a rectangle's two triangles, from -1 to 1.
fn side(i: i32) -> vec2<f32> {
    let k = array<i32, 6>(0, 1, 2, 2, 1, 3)[i % 6];
    return vec2<f32>(f32(k & 1), f32(k >> 1u)) * 2.0 - 1.0;
}

const NOWHERE = vec2<f32>(4.0e6, 4.0e6);

fn top_of(c: vec3<f32>) -> f32 { return max(c.r, max(c.g, c.b)); }

fn luma(c: vec3<f32>) -> f32 { return dot(c, vec3<f32>(0.299, 0.587, 0.114)); }

fn bump(x: f32, w: f32) -> f32 { return exp(-x * x / (w * w)); }

// Under the gray of the fog of war an effect is faint and gray.
fn dimmed(c: vec3<f32>, seen: u32) -> vec3<f32> {
    if (seen == 1u) { return mix(c, vec3<f32>(luma(c)), 0.8) * 0.25; }
    return c;
}

// The one shape is a part of what is drawn on, which has room for more: `part()` of it each way, by how fine the step is to be in this frame.
// `step_at` gives the four numbers of a place.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let c = side(corner) * 0.5 + 0.5;
    return BtmCorner(c * extent() * part(), vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return step_at(p.at / part()); }

fn part() -> f32 { return on_view(); }

fn extent() -> vec2<f32> { return btm_view.size + 8.0; }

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

// What takes effects and what gives light, as tags.wgsl puts it down: how well a pixel is seen (0 to 2), 4 where it is the terrain's own,
// 8 where it gives light, 16 for a beam, 32 where it is a model, 64 for a picture of an explosion, a flame or a shell, 128 where explosions throw so much light that nothing shows on it.
fn mask_at(p: vec2<i32>) -> u32 {
    if (any(p < vec2<i32>(0)) || any(p >= px(btm_view.size))) { return 0u; }
    return u32(btm_picture_pixel(R_tags, p).r * 255.0 + 0.5);
}

// Whether any of the pixels from `p` on gives light, in a square of `side` of them each way, an even number. The third number of the tags is 1
// where one does, and a read between four pixels has a share of each.
fn any_gives(p: vec2<i32>, side: i32) -> bool {
    let n = side / 2;
    for (var i = 0; i < n * n; i++) {
        let q = vec2<f32>(p + 2 * vec2<i32>(i % n, i / n)) + 1.0;
        if (btm_picture(R_tags, q / btm_view.scale).b > 0.0) { return true; }
    }
    return false;
}

// What a pixel shows, and how it faces (lib/seen.wgsl).
fn shown_at(p: vec2<i32>) -> f32 { return round(btm_picture_pixel(R_tags, p).g * 255.0); }

fn ground_at(p: vec2<i32>) -> bool {
    let m = mask_at(p);
    return (m & 4u) != 0u && (m & 3u) != 0u;
}

// The terrain's own pixel, with most of its neighbours the terrain's too.
fn is_ground(p: vec2<i32>) -> bool {
    if (!ground_at(p)) { return false; }
    let k = fine();
    return u32(ground_at(p + vec2<i32>(k, 0))) + u32(ground_at(p - vec2<i32>(k, 0)))
        + u32(ground_at(p + vec2<i32>(0, k))) + u32(ground_at(p - vec2<i32>(0, k))) >= 2u;
}

// The shape of what each pixel shows: the x and z of its normal, its height, and what it is. Places are in map axes from the view's
// corner: x to the right, y up, z down the map; the point (x, y, z) shows in row z - y / 2.
const GROUND = 0.0;
const MODEL = 1.0;
const WATER = 2.0;

fn noise(p: vec2<f32>) -> vec4<f32> { return btm_picture(R_noise, p * 256.0); }

// How many pixels of the map a texel of the shore's picture is, and how many there are.
const SHORE = 2048.0;
fn shore_step() -> f32 {
    let m = btm_map_size();
    for (var s = 4.0; s < 16.0; s *= 2.0) {
        if (max(m.x, m.y) / s <= SHORE && floor(m.x / s) * floor(m.y / s) <= 6000000.0) { return s; }
    }
    return 16.0;
}

// The same for a texel of the open water's, and of the colours of beach and sea.
const OPEN = 512.0;
fn open_step() -> f32 { let m = btm_map_size(); return 32.0 * ceil(max(m.x, m.y) / 32.0 / OPEN); }
const TONES = 512.0;
fn tone_step() -> f32 { let m = btm_map_size(); return 16.0 * ceil(max(m.x, m.y) / 16.0 / TONES); }

// How far a place of the map's picture is from the shore, above 0 in the water, and how deep the water is there.
fn shore(m: vec2<f32>) -> vec2<f32> {
    let size = btm_map_size();
    if (any(m < vec2<f32>(0.0)) || any(m >= size)) { return vec2<f32>(-999.0); }
    let step = shore_step();
    let s = btm_picture(R_shore, clamp(m / step, vec2<f32>(0.5), floor(size / step) - 0.5));
    // its last number is 1 when it is ready
    return select(s.rg, vec2<f32>(-999.0), s.b < 0.999);
}

// How far a place is out on the deep sea, 0 in the shallows and 1 over the deep.
fn far_out(s: vec2<f32>) -> f32 {
    return smoothstep(0.22, 0.85, clamp(s.x / 230.0, 0.0, 1.0) * 0.72 + clamp(s.y / 75.0, 0.0, 1.0) * 0.28);
}

// The distance and depth, the depth away from the shore taken from a little to the side, so that no edge of the heights' grid shows.
fn soft_shore(m: vec2<f32>, s: vec2<f32>) -> vec2<f32> {
    if (s.x < 12.0) { return s; }
    let to = (noise(m / 420.0).zw - 0.5) * 170.0 + (noise(m / 120.0).xy - 0.5) * 60.0;
    let there = shore(m + to * smoothstep(12.0, 70.0, s.x));
    return vec2<f32>(s.x, mix(s.y, max(there.y, 0.0), smoothstep(12.0, 50.0, s.x)));
}
const RUN_UP = 7.0;

// What the bed's shadow leaves of the picture: bluer the deeper it is, as the red is lost first.
fn sunk(dark: f32, deep: f32, seen: u32) -> vec3<f32> {
    let hue = mix(vec3<f32>(0.36, 0.40, 0.50), vec3<f32>(0.34, 0.50, 0.66), clamp(deep / 60.0, 0.0, 1.0));
    let x = shadow().x;
    return mix(vec3<f32>(1.0), hue, dark * mix(x, 1.0, 0.5 * step(0.001, x)) * select(1.0, 0.4, seen == 1u));
}

// A place in the pictures of the waves, which are drawn in a part of them.
fn in_waves(at: vec2<f32>) -> vec2<f32> { return clamp(at / waves_wide(), vec2<f32>(0.5), btm_view.size / waves_wide() - 0.5); }

// The scene: the world's picture, with the water over the terrain. Its colours may be brighter than white. Its last number is what a pixel
// shows and how it faces (lib/seen.wgsl), with 256 more where it gives light and 512 more for a beam.
fn scene_px(p: vec2<i32>) -> vec3<f32> { return btm_world(mid(p)); }

// A colour as the fog of war shows it where nothing sees the place now: the mean of its three parts, as the game's gray table has it.
fn as_seen(c: vec3<f32>, seen: u32) -> vec3<f32> { return select(c, vec3<f32>((c.r + c.g + c.b) / 3.0), seen == 1u); }

// The picture at a place between pixels, from those of the terrain only.
fn terrain_near(at: vec2<f32>, here: vec3<f32>) -> vec3<f32> {
    let base = floor(at - 0.5);
    let t = at - 0.5 - base;
    var sum = vec3<f32>(0.0);
    var all_ = 0.0;
    for (var i = 0u; i < 4u; i++) {
        let o = vec2<f32>(f32(i & 1u), f32(i >> 1u));
        let p = vec2<i32>(base + o);
        let w = mix(1.0 - t.x, t.x, o.x) * mix(1.0 - t.y, t.y, o.y);
        if (ground_at(p)) {
            sum += w * scene_px(p);
            all_ += w;
        }
    }
    if (all_ < 0.05) { return here; }
    return sum / all_;
}

fn tone(k: i32, m: vec2<f32>) -> vec4<f32> {
    let n = tone_step();
    let at = clamp(m / n, vec2<f32>(0.5), floor(btm_map_size() / n) - 0.5);
    if (k == 0) { return btm_picture(R_beach, at); }
    return btm_picture(R_sea, at);
}

// The coast in the map's own colours: wet ground, clear water with the ground showing through it, then the water's own colour, which
// gets deeper far out. `c` is the picture there, `mean` that without its grain. The painted shore isn't quite where the heights have
// it, so what is painted as water on low ground near the shore becomes wet ground too. Under the gray of the fog of war the picture is
// gray, and so is the coast: the same colours, each as the gray of the game's table.
fn coast(c: vec3<f32>, mean: vec3<f32>, m: vec2<f32>, shape: vec2<f32>, p: vec2<i32>, seen: u32) -> vec3<f32> {
    let s = soft_shore(m, shape);
    let sea = tone(1, m);
    let part = shallows() * sea.a;
    if (part <= 0.0) { return c; }
    let beach = tone(0, m);
    let n = noise(m / 150.0);
    let f = noise(m / 43.0);
    let d = s.x + ((n.x - 0.5) * 26.0 + (f.y - 0.5) * 12.0) * smoothstep(-26.0, 30.0, s.x);
    // more than grain is the edge of what is painted there
    let shown_beach = as_seen(beach.rgb, seen);
    let shown_sea = as_seen(sea.rgb, seen);
    let grain = clamp(c - mean, vec3<f32>(-0.07), vec3<f32>(0.07));
    // ground under water: a little of its hue goes, so that a meadow's shore isn't a meadow
    let ground = mix(beach.rgb, luma(beach.rgb) * vec3<f32>(1.10, 1.0, 0.82), 0.35 * (1.0 - smoothstep(0.55, 0.8, luma(beach.rgb))));
    let wet_ground = ground * vec3<f32>(0.80, 0.80, 0.79);
    if (d <= 0.0) {
        let low = (1.0 - smoothstep(10.0, 22.0, -s.y)) * smoothstep(-50.0, -34.0, s.x);
        let way = shown_sea - shown_beach;
        let is_water = smoothstep(0.12, 0.32, dot(mean - shown_beach, way) / max(dot(way, way), 0.002)) * low;
        // the wet rim, uneven, and only where the shore is flat
        let wander = (n.z - 0.5) * 14.0 + (f.x - 0.5) * 10.0;
        let rim = smoothstep(-11.0, -1.0, d + wander) * low * mix(0.45, 1.0, beach.a);
        var land = c;
        if (is_water > 0.0) {
            // the ground from a little further inland, where it is ground there
            let up = vec2<f32>(shore(m + vec2<f32>(8.0, 0.0)).x - shore(m - vec2<f32>(8.0, 0.0)).x, shore(m + vec2<f32>(0.0, 8.0)).x - shore(m - vec2<f32>(0.0, 8.0)).x);
            let q = p - vec2<i32>(normalize(up + vec2<f32>(1e-4)) * 28.0 * detail());
            var there = shown_beach;
            // and seen as well as this place is
            if (ground_at(q) && (mask_at(q) & 3u) == seen) {
                let found = scene_px(q);
                there = mix(found, there, smoothstep(0.12, 0.32, dot(found - shown_beach, way) / max(dot(way, way), 0.002)));
            }
            land = mix(c, there, is_water);
        }
        return mix(c, land * mix(vec3<f32>(1.0), as_seen(vec3<f32>(0.78, 0.79, 0.81), seen), rim), part);
    }
    // how much water the light goes through: cliffs drop off at once
    let way = d * mix(1.9, 1.0, beach.a) + clamp(s.y - 12.0, 0.0, 40.0) * 0.35;
    let through = exp(-way / vec3<f32>(15.0, 38.0, 46.0));
    let own = sea.rgb;
    let shallow = min(own * vec3<f32>(0.95, 1.45, 1.22) + vec3<f32>(0.03, 0.13, 0.10), vec3<f32>(1.0));
    let body = mix(shallow, own, smoothstep(8.0, 95.0, way + (n.w - 0.5) * 22.0));
    let clean = as_seen(wet_ground * through + body * (1.0 - through), seen);
    // out of the shallows the map's own painting comes back
    let near = 1.0 - smoothstep(80.0, 250.0, way);
    let deeper = mix(vec3<f32>(1.0), as_seen(vec3<f32>(0.66, 0.74, 0.86), seen), far_out(s) * (0.75 + 0.5 * (n.y - 0.5)));
    // Specks and faint edges in the painting go into the sea's own colour; what stands out from it more, as a reef does, stays.
    let off = abs(mean - shown_sea);
    let calm = mix(shown_sea, mean, smoothstep(0.07, 0.17, max(off.r, max(off.g, off.b))));
    let open = mix(mean, calm, 0.92);
    return mix(c, mix(open, clean, 0.94 * near) * deeper + grain * mix(0.10, 0.45, near), part);
}

fn step_at(at: vec2<f32>) -> vec4<f32> {
    let p = px(at);
    let base = scene_px(p);
    let tag = mask_at(p);
    let shows = shown_at(p);
    let number = shows + f32((tag & 24u) << 5u);
    if (!water_drawn() || (tag & 4u) == 0u) { return vec4<f32>(base, number); }
    return vec4<f32>(wet_at(p, at, base, shows % 4.0, tag & 3u), number);
}

fn wet_at(p: vec2<i32>, at: vec2<f32>, base: vec3<f32>, what: f32, seen: u32) -> vec3<f32> {
    let m = map_at(at);
    let s = shore(m);
    let beach = shallows() > 0.0;
    if (what != WATER && s.x < select(-RUN_UP - 4.0, -50.0, beach) || !is_ground(p)) { return base; }
    let web = btm_picture(R_caustics, in_waves(at));
    let wave = btm_picture(R_waves, in_waves(at));
    var under = vec3<f32>(1.0);
    if (web.a > 0.0 && what == WATER) { under = sunk(web.a, s.y, seen); }
    if (s.x < select(-RUN_UP - 4.0, -50.0, beach)) { return base * under; }
    let w = water_of();
    let slope = wave.xy;
    let wet = smoothstep(-1.0, 1.5, s.x);
    var c = base;
    if (wet > 0.0) {
        let steep = length(slope);
        if (steep > 0.004) { c = terrain_near((vec2<f32>(p) + 0.5) - slope * min(6.0, 5.0 / max(steep, 0.01)) * detail(), base); }
    }
    if (wet > 0.0 || beach) {
        var mean = c;
        if (w.caustics > 0.0 || beach) {
            // The map's water is painted with grain as fine as the web: it is calmed, so that the web can be seen on it.
            let near = btm_picture_pixel(R_around, vec2<i32>(at)) * 8.0;
            mean = (c + near.rgb) / (1.0 + near.a);
            c = mix(c, mean, 0.72 * min(w.caustics, 1.0) * wet);
        }
        if (beach) { c = coast(c, mean, m, s, p, seen); }
    }
    if (wet > 0.0) {
        c *= under;
        c += dimmed((c * 0.75 + vec3<f32>(0.05, 0.11, 0.12)) * web.rgb, seen);
        // the light on the slopes, from the top left as the game's
        let toward = dot(slope, vec2<f32>(0.62, 0.78));
        let lit = clamp(toward * 1.4, -0.28, 0.9);
        let normal = normalize(vec3<f32>(-slope * 1.3, 1.0));
        let glint = pow(max(dot(normal, normalize(vec3<f32>(-0.36, -0.46, 0.92))), 0.0), 90.0);
        let still = pow(normalize(vec3<f32>(-0.36, -0.46, 0.92)).z, 90.0);
        let shine = max(glint - still, 0.0);
        c += dimmed(c * lit * 0.8 + vec3<f32>(0.10, 0.15, 0.17) * max(lit, 0.0) + vec3<f32>(0.75, 0.85, 0.9) * shine * 0.55, seen);
        // light comes through the thin water of a crest
        c += dimmed((c * 0.35 + vec3<f32>(0.01, 0.05, 0.05)) * clamp(wave.z * 0.28, 0.0, 1.0) * wet, seen);
        c = max(c, vec3<f32>(0.0));
    } else {
        c *= under;
    }
    if (wave.w > 0.0) {
        let white = vec3<f32>(0.90, 0.96, 0.98) * (0.86 + 0.2 * noise(m / 23.0).w);
        c = mix(c, select(white, vec3<f32>(luma(white)) * 0.6, seen == 1u), wave.w * select(1.0, 0.3, seen == 1u));
    }
    return c;
}
