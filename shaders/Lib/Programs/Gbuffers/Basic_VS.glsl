//Basic_VS


#include "/Lib/Settings.glsl"
#include "/Lib/Utilities.glsl"


uniform vec2 taaJitter;

#if defined IS_IRIS && MC_VERSION >= 260300
	flat out float isBoatWaterMask;
#endif


flat out vec4 color;
out vec2 texCoord;
out vec3 normal;
out vec2 blockLight;
flat out float isLine;


void main(){
	gl_Position = ftransform();

	#ifdef TAA
		gl_Position.xy = taaJitter * gl_Position.w + gl_Position.xy;
	#endif

	color = gl_Color;
	texCoord = vec2(gl_TextureMatrix[0] * gl_MultiTexCoord0);
	normal = gl_NormalMatrix * gl_Normal;
	vec2 lmcoord = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
	blockLight = saturate(lmcoord * 1.103449 - 0.0689656);

	isLine = float(clamp(gl_MultiTexCoord1.xy, 0.0, 240.0) != gl_MultiTexCoord1.xy);

	#if defined IS_IRIS && MC_VERSION >= 260300
		// WATER_MASK has POSITION only. In the captured Iris 26.3 basic program,
		// missing UV/light inputs become (0.5,0.5)/(240,240); color is the draw's
		// ColorModulator (normally white). Do NOT depend on entityId: basic keeps
		// a fallback uniform, unlike the boat body's per-vertex entity data.
		// Leashes have brown vertex colors; selection boxes have alpha 0.4.
		isBoatWaterMask = float(all(equal(color, vec4(1.0)))
			&& all(equal(gl_MultiTexCoord0.xy, vec2(0.5)))
			&& all(equal(gl_MultiTexCoord1.xy, vec2(240.0))));

		// Basic uses flat, per-primitive color (no texture alpha). With explicit
		// early tests, alpha-discarded geometry must be culled before rasterizing
		// or it would leave invisible depth. Vanilla basic primitives have a
		// uniform alpha across their vertices, including leashes and outlines.
		if (color.a < 0.1) gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
	#endif
}
