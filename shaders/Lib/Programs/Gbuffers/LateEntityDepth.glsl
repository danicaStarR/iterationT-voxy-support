// 26.1+ draws translucent entity layers after the depthtex1 snapshot.
// Accepted coverage samples are shaded as surfaces by the original composite
// pipeline. Keep their depth independent of water drawn later in the frame.
#if defined IS_IRIS && MC_VERSION > 12111
uniform sampler2D colortex9;
/*
const int colortex9Format = R32F;
const bool colortex9Clear = true;
const vec4 colortex9ClearColor = vec4(1.0, 1.0, 1.0, 1.0);
*/
#endif

float OpaqueDepth(ivec2 coord){
	float depth = texelFetch(depthtex1, coord, 0).x;
	#if defined IS_IRIS && MC_VERSION > 12111
		depth = min(depth, texelFetch(colortex9, coord, 0).x);
	#endif
	return depth;
}

float OpaqueDepth(vec2 coord){
	float depth = textureLod(depthtex1, coord, 0.0).x;
	#if defined IS_IRIS && MC_VERSION > 12111
		ivec2 size = textureSize(colortex9, 0);
		ivec2 texel = clamp(ivec2(coord * vec2(size)), ivec2(0), size - 1);
		depth = min(depth, texelFetch(colortex9, texel, 0).x);
	#endif
	return depth;
}

bool LateEntitySurface(ivec2 coord){
	#if defined IS_IRIS && MC_VERSION > 12111
		float depth = texelFetch(colortex9, coord, 0).x;
		return depth < 1.0 && depth <= texelFetch(depthtex1, coord, 0).x;
	#else
		return false;
	#endif
}
