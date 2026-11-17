// Voxy injects uniforms and samplers from voxy.json before this patch.
// Do not include UniformDeclare.glsl or use screen-space derivatives here.
#include "/Lib/Settings.glsl"
#include "/Lib/Utilities.glsl"

vec3 VoxyWorldNormal(uint face){
	return vec3(uint((face >> 1u) == 2u),
				uint((face >> 1u) == 0u),
				uint((face >> 1u) == 1u)) * (float(face & 1u) * 2.0 - 1.0);
}

vec2 VoxyLightmap(vec2 lightMap){
	// Voxy supplies texture-space lightmap UVs, like vanilla's lmcoord.
	return saturate(lightMap * 1.103449 - 0.0689656);
}

float VoxyMaterial(uint customId){
	// customId is block.properties' ID, not iterationT's packed material ID.
	switch(customId){
		case 8u: return MATID_WATER;
		case 79u: return MATID_ICE;
		case 95u: return MATID_STAINEDGLASS;
		case 7000u: case 7010u: case 7011u:
		case 7020u: case 7021u: case 7040u: return MATID_GRASS;
		case 7030u: return MATID_LEAVES;
		case 89u: return MATID_GLOWSTONE;
		case 50u: return MATID_TORCH;
		case 10u: return MATID_LAVA;
		case 51u: return MATID_FIRE;
		case 76u: return MATID_REDSTONE_TORCH;
		case 55u: return MATID_REDSTONE;
		case 7100u: return MATID_SOULFIRE;
		case 7101u: return MATID_AMETHYST;
		case 7102u: return MATID_OXIDIZED_BULB;
		case 119u: return MATID_END_PORTAL;
		default: return MATID_LAND;
	}
}

vec3 VoxyViewPos(){
	vec2 coord = gl_FragCoord.xy * pixelSize;
	#ifdef TAA
		coord -= taaJitter * 0.5;
	#endif
	vec4 viewPos = vxProjInv * vec4(vec3(coord, gl_FragCoord.z) * 2.0 - 1.0, 1.0);
	return viewPos.xyz / viewPos.w;
}
