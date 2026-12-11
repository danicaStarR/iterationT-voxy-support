"""Optional headless OpenGL reproduction of the water-mask MRT state leak.

Run with RUN_BOAT_GL_TEST=1 python3 -m unittest discover -s tests -v.
Requires a surfaceless EGL OpenGL 3.3 implementation (e.g. Mesa llvmpipe).
This checks real color/depth writes, not Minecraft or Mixin transformation.
"""

import ctypes as C
import ctypes.util
import os
import pathlib
import re
import shutil
import subprocess
import tempfile
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]


def expand_shader(path):
    text = path.read_text()
    return re.sub(r'^\s*#include "([^"]+)"[^\n]*$',
                  lambda match: expand_shader(ROOT / "shaders" / match[1].lstrip("/")),
                  text, flags=re.MULTILINE)


@unittest.skipUnless(shutil.which("glslangValidator"), "glslangValidator required")
class BasicCompileTests(unittest.TestCase):
    def test_dimension_version_and_host_branches(self):
        temp_root = pathlib.Path("/tmp/opencode")
        with tempfile.TemporaryDirectory(prefix="boat-basic-glsl-",
                                         dir=temp_root if temp_root.is_dir() else None) as directory:
            for dimension in ("", "world-1/", "world1/"):
                for version, iris, voxy, taa in (
                    (11605, False, False, True),
                    (12111, True, False, True),
                    (260100, True, True, True),
                    (260200, True, False, True),
                    (260300, True, False, True),
                    (260300, True, True, False),
                    (260300, False, False, True),
                ):
                    with self.subTest(dimension=dimension, version=version,
                                      iris=iris, voxy=voxy, taa=taa):
                        files = []
                        for suffix, stage in (("vsh", "vert"), ("fsh", "frag")):
                            text = expand_shader(ROOT / "shaders" / f"{dimension}gbuffers_basic.{suffix}")
                            definitions = f"#define MC_VERSION {version}\n"
                            if iris:
                                definitions += "#define IS_IRIS\n"
                            if voxy:
                                definitions += "#define VOXY\n"
                            text = text.replace("#version 330 compatibility",
                                                "#version 330 compatibility\n" + definitions)
                            if not taa:
                                text = re.sub(r'^\s*#define TAA\s*$', '', text, flags=re.MULTILINE)
                            path = pathlib.Path(directory) / f"basic.{stage}"
                            path.write_text(text)
                            files.append(str(path))
                        result = subprocess.run(["glslangValidator", "-l", *files],
                                                text=True, capture_output=True)
                        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


@unittest.skipUnless(os.environ.get("RUN_BOAT_GL_TEST") == "1", "opt-in EGL test")
class BoatMRTTests(unittest.TestCase):
    def test_depth_only_mask_protects_every_output(self):
        egl = C.CDLL(ctypes.util.find_library("EGL") or "libEGL.so.1")
        gl = C.CDLL(ctypes.util.find_library("GL") or "libGL.so.1")

        def bind(lib, name, result, *arguments):
            func = getattr(lib, name)
            func.restype, func.argtypes = result, arguments
            return func

        def ints(*values):
            return (C.c_int * len(values))(*values)

        get_display = bind(egl, "eglGetPlatformDisplay", C.c_void_p,
                           C.c_uint, C.c_void_p, C.c_void_p)
        display = get_display(0x31DD, None, None)  # EGL_PLATFORM_SURFACELESS_MESA
        initialize = bind(egl, "eglInitialize", C.c_uint,
                          C.c_void_p, C.c_void_p, C.c_void_p)
        self.assertTrue(initialize(display, None, None), "EGL initialization failed")
        bind_api = bind(egl, "eglBindAPI", C.c_uint, C.c_uint)
        self.assertTrue(bind_api(0x30A2))  # EGL_OPENGL_API
        choose = bind(egl, "eglChooseConfig", C.c_uint, C.c_void_p,
                      C.c_void_p, C.c_void_p, C.c_int, C.c_void_p)
        config, count = C.c_void_p(), C.c_int()
        self.assertTrue(choose(display, ints(0x3033, 1, 0x3040, 8, 0x3038),
                               C.byref(config), 1, C.byref(count)))
        self.assertGreater(count.value, 0)
        create_surface = bind(egl, "eglCreatePbufferSurface", C.c_void_p,
                              C.c_void_p, C.c_void_p, C.c_void_p)
        surface = create_surface(display, config, ints(0x3057, 1, 0x3056, 1, 0x3038))
        create_context = bind(egl, "eglCreateContext", C.c_void_p,
                              C.c_void_p, C.c_void_p, C.c_void_p, C.c_void_p)
        context = create_context(display, config, None,
                                 ints(0x3098, 3, 0x30FB, 3, 0x3038))
        self.assertTrue(surface and context, "OpenGL 3.3 context creation failed")
        current = bind(egl, "eglMakeCurrent", C.c_uint, C.c_void_p,
                       C.c_void_p, C.c_void_p, C.c_void_p)
        self.assertTrue(current(display, surface, surface, context))
        try:
            create_shader = bind(gl, "glCreateShader", C.c_uint, C.c_uint)
            shader_source = bind(gl, "glShaderSource", None, C.c_uint, C.c_int,
                                 C.POINTER(C.c_char_p), C.c_void_p)
            compile_shader = bind(gl, "glCompileShader", None, C.c_uint)
            shader_status = bind(gl, "glGetShaderiv", None, C.c_uint, C.c_uint, C.c_void_p)
            program = bind(gl, "glCreateProgram", C.c_uint)()
            attach = bind(gl, "glAttachShader", None, C.c_uint, C.c_uint)
            sources = [
                (0x8B31, b"""#version 330
                void main() {
                    vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
                    gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
                }"""),
                (0x8B30, b"""#version 330
                layout(location=0) out vec4 albedo;
                layout(location=1) out vec4 normalLight;
                layout(location=2) out vec4 material;
                void main() {
                    albedo = vec4(1.0);
                    normalLight = vec4(0.5, 0.5, 1.0, 1.0);
                    material = vec4(0.0, 0.0, 1.1 / 255.0, 1.0);
                }"""),
            ]
            for kind, source in sources:
                shader = create_shader(kind)
                shader_source(shader, 1, (C.c_char_p * 1)(source), None)
                compile_shader(shader)
                status = C.c_int()
                shader_status(shader, 0x8B81, C.byref(status))
                self.assertTrue(status.value, "Reproduction shader failed to compile")
                attach(program, shader)
            bind(gl, "glLinkProgram", None, C.c_uint)(program)
            status = C.c_int()
            bind(gl, "glGetProgramiv", None, C.c_uint, C.c_uint, C.c_void_p)(
                program, 0x8B82, C.byref(status))
            self.assertTrue(status.value, "Reproduction shader failed to link")
            bind(gl, "glUseProgram", None, C.c_uint)(program)

            def gen(name, number=1):
                handles = (C.c_uint * number)()
                bind(gl, name, None, C.c_int, C.c_void_p)(number, handles)
                return handles

            framebuffer = gen("glGenFramebuffers")[0]
            bind(gl, "glBindFramebuffer", None, C.c_uint, C.c_uint)(0x8D40, framebuffer)
            textures = gen("glGenTextures", 4)
            bind_texture = bind(gl, "glBindTexture", None, C.c_uint, C.c_uint)
            image = bind(gl, "glTexImage2D", None, C.c_uint, C.c_int, C.c_int,
                         C.c_int, C.c_int, C.c_int, C.c_uint, C.c_uint, C.c_void_p)
            attach_texture = bind(gl, "glFramebufferTexture2D", None, C.c_uint,
                                  C.c_uint, C.c_uint, C.c_uint, C.c_int)
            for i, texture in enumerate(textures):
                bind_texture(0x0DE1, texture)
                if i < 3:
                    image(0x0DE1, 0, 0x8814, 1, 1, 0, 0x1908, 0x1406, None)  # RGBA32F
                    attachment = 0x8CE0 + i
                else:
                    image(0x0DE1, 0, 0x81A6, 1, 1, 0, 0x1902, 0x1405, None)  # DEPTH24
                    attachment = 0x8D00
                attach_texture(0x8D40, attachment, 0x0DE1, texture, 0)
            attachments = (C.c_uint * 3)(0x8CE0, 0x8CE1, 0x8CE2)
            bind(gl, "glDrawBuffers", None, C.c_int, C.c_void_p)(3, attachments)
            self.assertEqual(bind(gl, "glCheckFramebufferStatus", C.c_uint,
                                  C.c_uint)(0x8D40), 0x8CD5)
            vao = gen("glGenVertexArrays")[0]
            bind(gl, "glBindVertexArray", None, C.c_uint)(vao)
            bind(gl, "glViewport", None, C.c_int, C.c_int, C.c_int, C.c_int)(0, 0, 1, 1)
            bind(gl, "glEnable", None, C.c_uint)(0x0B71)  # depth test
            bind(gl, "glDepthFunc", None, C.c_uint)(0x0207)  # always
            mask = bind(gl, "glColorMask", None, *([C.c_ubyte] * 4))
            indexed_mask = bind(gl, "glColorMaski", None, C.c_uint, *([C.c_ubyte] * 4))
            clear = bind(gl, "glClearBufferfv", None, C.c_uint, C.c_int, C.c_void_p)
            draw = bind(gl, "glDrawArrays", None, C.c_uint, C.c_int, C.c_int)
            read_buffer = bind(gl, "glReadBuffer", None, C.c_uint)
            read = bind(gl, "glReadPixels", None, C.c_int, C.c_int, C.c_int,
                        C.c_int, C.c_uint, C.c_uint, C.c_void_p)
            baseline = (C.c_float * 4)(0.2, 0.3, 0.1, 0.2)

            def reset():
                mask(1, 1, 1, 1)
                for i in range(3):
                    clear(0x1800, i, baseline)
                clear(0x1801, 0, (C.c_float * 1)(1.0))

            def colors():
                result = []
                for i in range(3):
                    value = (C.c_float * 4)()
                    read_buffer(0x8CE0 + i)
                    read(0, 0, 1, 1, 0x1908, 0x1406, value)
                    result.append(tuple(value))
                return result

            reset()
            indexed_mask(0, 0, 0, 0, 0)  # unpatched vanilla single-target pipeline
            draw(4, 0, 3)
            before = colors()
            self.assertEqual(before[0], tuple(baseline))
            self.assertEqual(before[1][2:], (1.0, 1.0))  # lightmap corrupted to fullbright
            self.assertNotEqual(before[2], tuple(baseline))

            reset()
            mask(0, 0, 0, 0)  # patched broadcast via GlStateManager
            draw(4, 0, 3)
            self.assertEqual(colors(), [tuple(baseline)] * 3)
            depth = (C.c_float * 1)()
            read(0, 0, 1, 1, 0x1902, 0x1406, depth)
            self.assertAlmostEqual(depth[0], 0.5, places=5)  # water occlusion preserved
            mask(1, 1, 1, 1)  # next normal draw restores every attachment
            draw(4, 0, 3)
            self.assertEqual(colors()[1][2:], (1.0, 1.0))

            # Run the actual basic fragment shader and vertex classification,
            # adapting only legacy vertex inputs to controllable core uniforms.
            vertex = expand_shader(ROOT / "shaders/gbuffers_basic.vsh")
            fragment = expand_shader(ROOT / "shaders/gbuffers_basic.fsh")
            vertex = vertex.replace("gl_Position = ftransform();", """
                vec2 p = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
                gl_Position = vec4(p * 2.0 - 1.0, testDepth, 1.0);
            """)
            for old, new in {
                "gl_Color": "testColor",
                "gl_TextureMatrix[0]": "mat4(1.0)",
                "gl_TextureMatrix[1]": "mat4(1.0 / 256.0)",
                "gl_NormalMatrix": "mat3(1.0)",
                "gl_Normal": "vec3(0.0, 0.0, 1.0)",
                "gl_MultiTexCoord0": "vec4(testTexCoord, 0.0, 1.0)",
                "gl_MultiTexCoord1": "vec4(testLightmap, 0.0, 1.0)",
            }.items():
                vertex = vertex.replace(old, new)
            vertex = vertex.replace("#version 330 compatibility", """#version 330 core
                #define IS_IRIS
                #define MC_VERSION 260300
                uniform vec4 testColor;
                uniform vec2 testTexCoord;
                uniform vec2 testLightmap;
                uniform float testDepth;
                uniform int entityId;
            """)
            fragment = fragment.replace("#version 330 compatibility", """#version 330 core
                #define IS_IRIS
                #define MC_VERSION 260300
            """)
            actual_program = bind(gl, "glCreateProgram", C.c_uint)()
            for kind, source in ((0x8B31, vertex), (0x8B30, fragment)):
                shader = create_shader(kind)
                shader_source(shader, 1, (C.c_char_p * 1)(source.encode()), None)
                compile_shader(shader)
                shader_status(shader, 0x8B81, C.byref(status))
                log = C.create_string_buffer(8192)
                bind(gl, "glGetShaderInfoLog", None, C.c_uint, C.c_int,
                     C.c_void_p, C.c_void_p)(shader, len(log), None, log)
                self.assertTrue(status.value, log.value.decode())
                attach(actual_program, shader)
            bind(gl, "glLinkProgram", None, C.c_uint)(actual_program)
            bind(gl, "glGetProgramiv", None, C.c_uint, C.c_uint, C.c_void_p)(
                actual_program, 0x8B82, C.byref(status))
            self.assertTrue(status.value, "Actual basic shaders failed to link")
            bind(gl, "glUseProgram", None, C.c_uint)(actual_program)
            location = bind(gl, "glGetUniformLocation", C.c_int, C.c_uint, C.c_char_p)
            uniform1i = bind(gl, "glUniform1i", None, C.c_int, C.c_int)
            uniform1f = bind(gl, "glUniform1f", None, C.c_int, C.c_float)
            uniform2f = bind(gl, "glUniform2f", None, C.c_int, C.c_float, C.c_float)
            uniform4f = bind(gl, "glUniform4f", None, C.c_int, *([C.c_float] * 4))

            def inputs(entity=41, color=(1, 1, 1, 1), light=(240, 240), uv=(0.5, 0.5), z=0):
                uniform1i(location(actual_program, b"entityId"), entity)
                uniform4f(location(actual_program, b"testColor"), *color)
                uniform2f(location(actual_program, b"testTexCoord"), *uv)
                uniform2f(location(actual_program, b"testLightmap"), *light)
                uniform1f(location(actual_program, b"testDepth"), z)

            def depth_value():
                read(0, 0, 1, 1, 0x1902, 0x1406, depth)
                return depth[0]

            # Basic's fallback entity uniform need not describe the queued boat.
            # The old entity == 41 condition leaks MRT colors for 0/-1/other IDs.
            for entity in (41, 0, -1, 7003):
                with self.subTest(water_mask_entity=entity):
                    reset()
                    indexed_mask(0, 0, 0, 0, 0)  # deliberately UNPATCHED Iris mask
                    inputs(entity=entity)
                    draw(4, 0, 3)
                    self.assertEqual(colors(), [tuple(baseline)] * 3)
                    self.assertAlmostEqual(depth_value(), 0.5, places=5)

            # The resulting depth really occludes later water/geometry behind it.
            mask(1, 1, 1, 1)
            bind(gl, "glDepthFunc", None, C.c_uint)(0x0201)  # LESS
            inputs(entity=-1, color=(0.8, 0.7, 0.6, 1), z=0.5)
            draw(4, 0, 3)
            self.assertEqual(colors(), [tuple(baseline)] * 3)
            self.assertAlmostEqual(depth_value(), 0.5, places=5)
            inputs(entity=-1, color=(0.8, 0.7, 0.6, 1), z=-0.5)
            draw(4, 0, 3)
            self.assertNotEqual(colors()[1], tuple(baseline))
            self.assertAlmostEqual(depth_value(), 0.25, places=5)

            # Iris 26.3 uses reversed hardware depth. The technique does not
            # depend on LESS vs GREATER, or on forward vs reverse clear depth.
            reset()
            clear(0x1801, 0, (C.c_float * 1)(0.0))
            bind(gl, "glDepthFunc", None, C.c_uint)(0x0204)  # GREATER
            indexed_mask(0, 0, 0, 0, 0)
            inputs()
            draw(4, 0, 3)
            self.assertEqual(colors(), [tuple(baseline)] * 3)
            self.assertAlmostEqual(depth_value(), 0.5, places=5)
            mask(1, 1, 1, 1)
            inputs(entity=-1, color=(0.8, 0.7, 0.6, 1), z=-0.5)
            draw(4, 0, 3)
            self.assertEqual(colors(), [tuple(baseline)] * 3)
            inputs(entity=-1, color=(0.8, 0.7, 0.6, 1), z=0.5)
            draw(4, 0, 3)
            self.assertNotEqual(colors()[1], tuple(baseline))
            self.assertAlmostEqual(depth_value(), 0.75, places=5)
            bind(gl, "glDepthFunc", None, C.c_uint)(0x0201)  # LESS

            for label, kwargs in (
                ("boat leash", {"color": (0.5, 0.4, 0.3, 1)}),
                ("ordinary colored basic", {"entity": -1, "color": (0.8, 0.7, 0.6, 1)}),
                ("block outline", {"entity": -1, "color": (0, 0, 0, 0.4)}),
                ("non-default boat basic", {"light": (8, 8)}),
                ("non-default UV basic", {"uv": (0, 0)}),
            ):
                with self.subTest(label=label):
                    reset()
                    inputs(**kwargs)
                    draw(4, 0, 3)
                    self.assertNotEqual(colors()[0], tuple(baseline))
                    self.assertNotEqual(colors()[1], tuple(baseline))
                    self.assertAlmostEqual(depth_value(), 0.5, places=5)

            # Vertex culling keeps the old alpha-discard behavior under early tests.
            for alpha in (0, 0.05, 0.099):
                with self.subTest(discarded_alpha=alpha):
                    reset()
                    inputs(entity=-1, color=(1, 1, 1, alpha))
                    draw(4, 0, 3)
                    self.assertEqual(colors(), [tuple(baseline)] * 3)
                    self.assertAlmostEqual(depth_value(), 1, places=5)
            self.assertEqual(bind(gl, "glGetError", C.c_uint)(), 0)
        finally:
            current(display, None, None, None)
            bind(egl, "eglDestroyContext", C.c_uint, C.c_void_p, C.c_void_p)(display, context)
            bind(egl, "eglDestroySurface", C.c_uint, C.c_void_p, C.c_void_p)(display, surface)
            bind(egl, "eglTerminate", C.c_uint, C.c_void_p)(display)
