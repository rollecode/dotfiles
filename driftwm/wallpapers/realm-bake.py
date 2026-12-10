#!/usr/bin/env python3
"""Bake one frame of a driftwm background shader over a base image into a PNG.

The result is a static wallpaper: driftwm shows it as a plain texture, so the
GPU stops re-running the shader on every redraw.

Usage: realm-bake.py SHADER BASE OUT WIDTH HEIGHT [--time T]
"""
import argparse
import os

os.environ.setdefault("PYOPENGL_PLATFORM", "egl")

import numpy as np
from OpenGL import EGL
from OpenGL import GLES2 as gl
from PIL import Image

VERTEX = """
attribute vec2 pos;
varying vec2 v_coords;
void main() {
  v_coords = vec2(pos.x * 0.5 + 0.5, pos.y * 0.5 + 0.5);
  gl_Position = vec4(pos, 0.0, 1.0);
}
"""


def egl_context():
  display = EGL.eglGetDisplay(EGL.EGL_DEFAULT_DISPLAY)
  EGL.eglInitialize(display, None, None)
  attrs = [EGL.EGL_RENDERABLE_TYPE, EGL.EGL_OPENGL_ES2_BIT, EGL.EGL_NONE]
  config = EGL.EGLConfig()
  count = EGL.EGLint()
  EGL.eglChooseConfig(display, attrs, config, 1, count)
  EGL.eglBindAPI(EGL.EGL_OPENGL_ES_API)
  context = EGL.eglCreateContext(display, config, EGL.EGL_NO_CONTEXT,
                                 [EGL.EGL_CONTEXT_CLIENT_VERSION, 2, EGL.EGL_NONE])
  # Surfaceless: everything renders into a framebuffer object.
  EGL.eglMakeCurrent(display, EGL.EGL_NO_SURFACE, EGL.EGL_NO_SURFACE, context)


def compile_shader(kind, source):
  shader = gl.glCreateShader(kind)
  gl.glShaderSource(shader, source)
  gl.glCompileShader(shader)
  if not gl.glGetShaderiv(shader, gl.GL_COMPILE_STATUS):
    raise SystemExit(gl.glGetShaderInfoLog(shader).decode())
  return shader


def render(fragment, width, height, time):
  program = gl.glCreateProgram()
  gl.glAttachShader(program, compile_shader(gl.GL_VERTEX_SHADER, VERTEX))
  gl.glAttachShader(program, compile_shader(gl.GL_FRAGMENT_SHADER, fragment))
  gl.glBindAttribLocation(program, 0, "pos")
  gl.glLinkProgram(program)
  gl.glUseProgram(program)

  texture = gl.glGenTextures(1)
  gl.glBindTexture(gl.GL_TEXTURE_2D, texture)
  gl.glTexImage2D(gl.GL_TEXTURE_2D, 0, gl.GL_RGBA, width, height, 0, gl.GL_RGBA, gl.GL_UNSIGNED_BYTE, None)
  framebuffer = gl.glGenFramebuffers(1)
  gl.glBindFramebuffer(gl.GL_FRAMEBUFFER, framebuffer)
  gl.glFramebufferTexture2D(gl.GL_FRAMEBUFFER, gl.GL_COLOR_ATTACHMENT0, gl.GL_TEXTURE_2D, texture, 0)
  gl.glViewport(0, 0, width, height)

  for name, value in {"size": (width, height), "u_camera": (0.0, 0.0)}.items():
    gl.glUniform2f(gl.glGetUniformLocation(program, name), *value)
  for name, value in {"u_time": time, "u_zoom": 1.0}.items():
    gl.glUniform1f(gl.glGetUniformLocation(program, name), value)

  quad = np.array([-1, -1, 1, -1, -1, 1, 1, 1], dtype=np.float32)
  gl.glEnableVertexAttribArray(0)
  gl.glVertexAttribPointer(0, 2, gl.GL_FLOAT, False, 0, quad)
  gl.glDrawArrays(gl.GL_TRIANGLE_STRIP, 0, 4)

  pixels = np.empty((height, width, 4), dtype=np.uint8)
  gl.glReadPixels(0, 0, width, height, gl.GL_RGBA, gl.GL_UNSIGNED_BYTE, pixels)
  return pixels


def cover(image, width, height):
  scale = max(width / image.width, height / image.height)
  resized = image.resize((round(image.width * scale), round(image.height * scale)), Image.LANCZOS)
  left = (resized.width - width) // 2
  top = (resized.height - height) // 2
  return resized.crop((left, top, left + width, top + height))


def main():
  parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
  parser.add_argument("shader")
  parser.add_argument("base")
  parser.add_argument("out")
  parser.add_argument("width", type=int)
  parser.add_argument("height", type=int)
  parser.add_argument("--time", type=float, default=0.0)
  args = parser.parse_args()

  egl_context()
  with open(os.path.expanduser(args.shader)) as f:
    realm = render(f.read(), args.width, args.height, args.time).astype(np.float32) / 255

  base = np.asarray(cover(Image.open(args.base).convert("RGB"), args.width, args.height), np.float32) / 255
  # The shader writes premultiplied colour, the way driftwm blends it over swaybg.
  out = realm[..., :3] + base * (1 - realm[..., 3:4])
  Image.fromarray((out.clip(0, 1) * 255).round().astype(np.uint8)).save(args.out)
  print(args.out)


if __name__ == "__main__":
  main()
