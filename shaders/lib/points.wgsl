fn normal_of(s: vec4<f32>) -> vec3<f32> { return vec3<f32>(s.x, sqrt(max(1.0 - s.x * s.x - s.y * s.y, 0.0)), s.y); }

fn point_of(at: vec2<f32>, h: f32) -> vec3<f32> { return vec3<f32>(at.x, h, at.y + h * 0.5); }
