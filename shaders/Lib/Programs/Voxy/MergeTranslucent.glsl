// Included by the final deferred pass in each dimension, before vanilla water.
#ifdef VOXY
uniform sampler2D colortex16;
uniform sampler2D colortex17;
uniform sampler2D vxDepthTexOpaque;
uniform sampler2D vxDepthTexTrans;
uniform sampler2D depthtex1;

void VoxyMergeTranslucent(inout vec4 data4, inout vec4 data6, ivec2 coord){
	float vanillaDepth = texelFetch(depthtex1, coord, 0).x;
	float opaqueDepth = texelFetch(vxDepthTexOpaque, coord, 0).x;
	float translucentDepth = texelFetch(vxDepthTexTrans, coord, 0).x;
	// The translucent depth texture starts as a copy of opaque depth.
	// Strict comparison avoids treating opaque terrain / empty sky as water.
	if (vanillaDepth == 1.0 && translucentDepth < opaqueDepth){
		data4 = texelFetch(colortex16, coord, 0);
		data6 = texelFetch(colortex17, coord, 0);
	}
}
#endif
