#ifdef SUN_STRONG_GLARE

// Evaluate at the fullscreen vertices rather than per fragment. Sampling
// across the solar disc gives partial occlusion at terrain and foliage edges.
float SunGlareDepthVisibility(vec2 lightUV, float discRadius){
	const vec2 disc[13] = vec2[13](
		vec2(0.0),
		vec2(0.45, 0.0), vec2(-0.45, 0.0), vec2(0.0, 0.45), vec2(0.0, -0.45),
		vec2(0.85, 0.0), vec2(-0.85, 0.0), vec2(0.0, 0.85), vec2(0.0, -0.85),
		vec2(0.60, 0.60), vec2(-0.60, 0.60), vec2(0.60, -0.60), vec2(-0.60, -0.60)
	);
	vec2 jitter = vec2(0.0);
	#ifdef TAA
		jitter = taaJitter * 0.5;
	#endif
	float total = 0.0;
	for (int i = 0; i < 13; ++i){
		vec2 sampleUV = lightUV + disc[i] * vec2(discRadius / aspectRatio, discRadius) + jitter;
		vec2 safeUV = clamp(sampleUV, pixelSize * 0.5, 1.0 - pixelSize * 0.5);
		float inside = float(all(greaterThanEqual(sampleUV, vec2(0.0))) && all(lessThanEqual(sampleUV, vec2(1.0))));
		float sky = step(1.0, textureLod(depthtex0, safeUV, 0.0).r);
		// Include 26.1+ late translucent-entity coverage as well as vanilla depth.
		sky *= step(1.0, OpaqueDepth(safeUV));
		#ifdef LOD_MOD_ACTIVE
			sky *= step(1.0, textureLod(dhDepthTex0, safeUV, 0.0).r);
		#endif
		total += sky * inside;
	}
	return total / 13.0;
}

float SunGlareVisibility(vec3 sunWorld, vec3 sunView, out vec2 lightUV){
	lightUV = vec2(0.5);
	#ifdef CAVE_MODE
		return 0.0;
	#endif
	// Reject the moon, the back of the camera, and invalid projection denominators.
	if (sunWorld.y <= -0.015 || sunView.z >= -0.02 || isEyeInWater != 0) return 0.0;
	vec4 clip = gbufferProjection * vec4(sunView, 0.0);
	if (clip.w <= 1e-5) return 0.0;
	lightUV = clip.xy / clip.w * 0.5 + 0.5;
	if (any(lessThan(lightUV, vec2(-0.02))) || any(greaterThan(lightUV, vec2(1.02)))) return 0.0;

	vec2 edge = min(lightUV, 1.0 - lightUV);
	float screenFade = smoothstep(0.0, 0.025, min(edge.x, edge.y));
	float daylight = smoothstep(-0.015, 0.07, sunWorld.y);
	float weather = pow(1.0 - saturate(wetness), 2.0);
	float status = 1.0;
	#ifndef DISABLE_BLINDNESS_DARKNESS
		status = saturate(1.0 - blindness - darknessFactor);
	#endif
	float tileSize = min(SKY_IMAGE_RESOLUTION, floor(min(screenSize.x / 3.3, screenSize.y * 0.45)));
	float clouds = saturate(textureLod(colortex2, ProjectSky(sunWorld, tileSize), 0.0).a);
	// The sky atlas already stores planar + volumetric cloud transmittance.
	float discRadius = max(gbufferProjection[1][1] * 0.00235, pixelSize.y * 1.5);
	return screenFade * daylight * weather * status * clouds * clouds * SunGlareDepthVisibility(lightUV, discRadius);
}

#endif
