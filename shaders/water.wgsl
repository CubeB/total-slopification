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
            let q = p - vec2<i32>(normalize(up + vec2<f32>(1e-4)) * 28.0 * btm_view.scale);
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

fn effect(at: vec2<f32>) -> vec4<f32> {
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
        if (steep > 0.004) { c = terrain_near((vec2<f32>(p) + 0.5) - slope * min(6.0, 5.0 / max(steep, 0.01)) * btm_view.scale, base); }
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
