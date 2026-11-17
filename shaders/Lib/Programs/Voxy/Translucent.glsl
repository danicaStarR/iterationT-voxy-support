#include "/Lib/Programs/Voxy/Common.glsl"
#include "/Lib/IndividualFounctions/WaterWaves.glsl"

// Voxy translucency runs before deferred. Keep it separate from colortex4/6,
// which deferred reuses for cloud noise and initializes again afterwards.
layout(location = 0) out vec4 voxyOutput16;
layout(location = 1) out vec4 voxyOutput17;

void voxy_emitFragment(VoxyFragmentParameters parameters){
	vec4 albedo = parameters.sampledColour * parameters.tinting;
	float materialIDs = VoxyMaterial(parameters.customId);
	if (materialIDs == MATID_LAND) materialIDs = MATID_STAINEDGLASS;
	bool iswater = materialIDs == MATID_WATER;
	vec3 worldNormal = VoxyWorldNormal(parameters.face);
	vec3 viewNormal = normalize(mat3(gbufferModelView) * worldNormal);
	vec3 viewPos = VoxyViewPos();

	if (iswater){
		vec3 worldPos = mat3(gbufferModelViewInverse) * viewPos + gbufferModelViewInverse[3].xyz + cameraPosition;
		vec3 tangent;
		vec3 bitangent;
		if (abs(worldNormal.y) > 0.5){
			tangent = vec3(1.0, 0.0, 0.0);
			bitangent = vec3(0.0, 0.0, 1.0);
		}else if (abs(worldNormal.x) > 0.5){
			tangent = vec3(0.0, 0.0, -worldNormal.x);
			bitangent = vec3(0.0, -1.0, 0.0);
		}else{
			tangent = vec3(worldNormal.z, 0.0, 0.0);
			bitangent = vec3(0.0, -1.0, 0.0);
		}
		mat3 tbn = mat3(gbufferModelView) * mat3(tangent, bitangent, worldNormal);
		vec3 waterNormal = tbn * GetWavesNormal(worldPos, 18.0);
		vec3 viewDir = normalize(-viewPos);
		viewNormal = normalize(waterNormal + (tbn[2] / (max(0.0, dot(tbn[2], viewDir)) + 0.001)) * 0.3);
	}

	#ifdef WHITE_DEBUG_WORLD
		albedo.rgb = vec3(1.0);
	#endif
	voxyOutput16 = vec4(EncodeNormal(viewNormal), VoxyLightmap(parameters.lightMap));
	voxyOutput17 = vec4(Pack2x8(albedo.rg), Pack2x8(albedo.ba), (materialIDs + 0.1) / 255.0, float(iswater));
}
