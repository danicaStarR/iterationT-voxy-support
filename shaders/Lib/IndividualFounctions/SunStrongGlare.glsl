// HDR lens response with optional screen-space depth shafts.
#ifdef SUN_STRONG_GLARE

vec3 SunStrongGlare(vec2 uv, vec2 lightUV, float visibility, vec3 sunlight){
	if (visibility <= 0.0 || SUN_STRONG_GLARE_STRENGTH <= 0.0) return vec3(0.0);

	// Angular sizing: stable across resolution, aspect ratio and camera zoom.
	float zoom = clamp(gbufferProjection[1][1] * 0.7, 0.35, 4.0);
	float scale = max(zoom * SUN_STRONG_GLARE_SIZE, 0.05);
	vec2 p = (uv - lightUV) * vec2(aspectRatio, 1.0) / scale;
	float r2 = dot(p, p);
	float radius = sqrt(r2);
	vec3 warm = vec3(1.0, 0.70, 0.36);
	vec3 white = vec3(1.0, 0.94, 0.82);

	// Warm source with a broad low-frequency veil and a brighter central bloom.
	float core = 1.2 * exp2(-r2 * 9500.0);
	float shoulder = 0.24 / (1.0 + r2 * 300.0);
	shoulder *= exp2(-r2 * 6.0);
	float halo = 0.065 * exp2(-r2 * 13.0);
	float veil = 0.012 * exp2(-r2 * 3.2);
	vec3 optics = white * (core + shoulder) + vec3(1.0, 0.79, 0.50) * halo
		+ vec3(0.72, 0.39, 0.17) * veil;

	// Amber anamorphic streak; a positive offset moves it below the solar core.
	vec2 streakP = p + vec2(0.0, SUN_STRONG_GLARE_STREAK_OFFSET / scale);
	float lineWidth = max(0.0030, pixelSize.y / scale * 2.0);
	float lineY = streakP.y / lineWidth;
	float line = exp2(-lineY * lineY);
	float skirt = exp2(-lineY * lineY / 20.25);
	float lineFalloff = exp2(-abs(streakP.x) * 0.55) / (1.0 + abs(streakP.x) * 0.62);
	float hotLine = exp2(-lineY * lineY * 0.20) * exp2(-abs(streakP.x) * 0.95);
	optics += vec3(1.0, 0.40, 0.12) * (line * 0.055 + skirt * 0.009) * lineFalloff * SUN_STRONG_GLARE_STREAK;
	optics += vec3(1.0, 0.70, 0.35) * hotLine * 0.012 * SUN_STRONG_GLARE_STREAK;

	// Subdued diffraction rays; the wide glare remains the dominant shape.
	float angle = atan(p.y, p.x + 1e-7);
	float rays = pow(0.5 + 0.5 * cos(angle * 8.0 + 0.35), 12.0);
	optics += white * rays * exp2(-radius * 30.0) * smoothstep(0.012, 0.04, radius) * 0.006;

	// A small, deliberately restrained pair of warm internal lens reflections.
	vec2 axis = (lightUV - 0.5) * vec2(aspectRatio, 1.0) / scale;
	vec2 centered = (uv - 0.5) * vec2(aspectRatio, 1.0) / scale;
	vec2 g0 = centered + axis * 0.55;
	vec2 g1 = centered + axis * 1.15;
	float ghost = exp2(-dot(g0, g0) * 75.0) * 0.008;
	float ringRadius = length(g1);
	float ringOffset = (ringRadius - 0.072) / 0.022;
	float ghostRing = exp2(-ringOffset * ringOffset) * 0.003;
	float axisFade = smoothstep(0.03, 0.28, length(axis));
	float ghost2 = exp2(-dot(centered - axis * 0.82, centered - axis * 0.82) * 42.0) * 0.0035;
	optics += (vec3(1.0, 0.35, 0.10) * (ghost + ghost2) + warm * ghostRing) * axisFade * SUN_STRONG_GLARE_GHOSTS;

	// Low-cost screen-space shafts: sample the ray toward the sun and reveal
	// them where scene depth interrupts the path. Keeps clear sky mostly clean.
	#ifdef SUN_STRONG_GLARE_RAYS
		if (SUN_STRONG_GLARE_RAY_STRENGTH > 0.0){
			float rayOcclusion = 0.0;
			vec2 rayStep = (lightUV - uv) * 0.125;
			for (int i = 1; i <= 8; ++i){
				vec2 sampleUV = clamp(uv + rayStep * float(i), pixelSize * 0.5, 1.0 - pixelSize * 0.5);
				float sceneDepth = textureLod(depthtex0, sampleUV, 0.0).r;
				float blocker = 1.0 - smoothstep(0.9995, 1.0, sceneDepth);
				rayOcclusion += blocker * (1.0 - float(i) / 10.0);
			}
			rayOcclusion *= 0.125 * step(1.0, textureLod(depthtex0, uv, 0.0).r);
			optics += vec3(1.0, 0.68, 0.37) * rayOcclusion * SUN_STRONG_GLARE_RAY_STRENGTH * 0.08;
		}
	#endif

	// Scene-linear units, before bloom/exposure/tonemapping. Atmosphere supplies
	// the sunset tint; the bounded visibility prevents HDR spikes at the horizon.
	return optics * max(sunlight, vec3(0.0)) * (clamp(visibility, 0.0, 1.0) * SUN_STRONG_GLARE_STRENGTH / MAIN_OUTPUT_FACTOR);
}

#endif
