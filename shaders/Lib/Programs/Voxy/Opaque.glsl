#include "/Lib/Programs/Voxy/Common.glsl"

layout(location = 0) out vec4 gbufferOutput0;
layout(location = 1) out vec4 gbufferOutput3;
layout(location = 2) out vec4 gbufferOutput5;

void voxy_emitFragment(VoxyFragmentParameters parameters){
	vec3 albedo = parameters.sampledColour.rgb * parameters.tinting.rgb;
	vec3 worldNormal = VoxyWorldNormal(parameters.face);
	vec3 viewNormal = normalize(mat3(gbufferModelView) * worldNormal);
	vec2 blockLight = VoxyLightmap(parameters.lightMap);
	float materialIDs = VoxyMaterial(parameters.customId);
	if (parameters.customId == 213u) blockLight.x = min(blockLight.x, 0.85);

	#ifdef WHITE_DEBUG_WORLD
		albedo = vec3(1.0);
	#endif

	float wet = 0.0;
	#ifdef ENABLE_PBR
		#ifdef DIMENSION_MAIN
			#ifndef DISABLE_LOCAL_PRECIPITATION
				wet = wetness * (1.0 - eyeSnowySmooth) * (1.0 - eyeNoPrecipitationSmooth) + SURFACE_WETNESS;
			#else
				wet = wetness + SURFACE_WETNESS;
			#endif
			wet *= saturate(blockLight.y * 10.0 - 9.0);
		#else
			wet = SURFACE_WETNESS;
		#endif
		wet *= 0.5 * saturate(worldNormal.y * 0.5 + 0.5);
		wet *= saturate(abs(materialIDs - MATID_LAVA - 0.5) - 0.5);
	#endif

	gbufferOutput0 = vec4(albedo, 1.0);
	gbufferOutput3 = vec4(EncodeNormal(viewNormal), blockLight);
	gbufferOutput5 = vec4(0.0, 0.0, (materialIDs + 0.1) / 255.0, Pack2x8(vec2(wet, 1.0)));
}
