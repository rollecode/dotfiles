#!/usr/bin/env python3
"""Bake a driftwm background shader over a star image into one static canvas.

driftwm then streams the result as a tile background: it pans and zooms with
the canvas, and the GPU stops re-running the shader on every redraw.

Usage: realm-bake.py SHADER STARS OUT WIDTH HEIGHT [--time T] [--span S]
OUT ending in .tif becomes a pyramidal TIFF for type = "tile"; anything else
is saved as a plain image.
"""
import argparse
import os
import subprocess
import tempfile

os.environ.setdefault("PYOPENGL_PLATFORM", "egl")

import numpy as np
from scipy.ndimage import gaussian_filter
from OpenGL import EGL
from OpenGL import GLES3 as gl
from PIL import Image

BLOCK = 4096
STARS_BLUR = 4
FRAMES = 24
SPAN = 60.0

VERTEX = """
attribute vec2 pos;
uniform vec2 u_v0;
uniform vec2 u_v1;
varying vec2 v_coords;
void main() {
  v_coords = mix(u_v0, u_v1, pos * 0.5 + 0.5);
  gl_Position = vec4(pos, 0.0, 1.0);
}
"""


def egl_context():
  display = EGL.eglGetDisplay(EGL.EGL_DEFAULT_DISPLAY)
  EGL.eglInitialize(display, None, None)
  config = EGL.EGLConfig()
  count = EGL.EGLint()
  EGL.eglChooseConfig(display, [EGL.EGL_RENDERABLE_TYPE, EGL.EGL_OPENGL_ES3_BIT, EGL.EGL_NONE], config, 1, count)
  EGL.eglBindAPI(EGL.EGL_OPENGL_ES_API)
  context = EGL.eglCreateContext(display, config, EGL.EGL_NO_CONTEXT,
                                 [EGL.EGL_CONTEXT_CLIENT_VERSION, 3, EGL.EGL_NONE])
  # Surfaceless: everything renders into a framebuffer object.
  EGL.eglMakeCurrent(display, EGL.EGL_NO_SURFACE, EGL.EGL_NO_SURFACE, context)


def compile_shader(kind, source):
  shader = gl.glCreateShader(kind)
  gl.glShaderSource(shader, source)
  gl.glCompileShader(shader)
  if not gl.glGetShaderiv(shader, gl.GL_COMPILE_STATUS):
    raise SystemExit(gl.glGetShaderInfoLog(shader).decode())
  return shader


def build_program(fragment, width, height, time):
  program = gl.glCreateProgram()
  gl.glAttachShader(program, compile_shader(gl.GL_VERTEX_SHADER, VERTEX))
  gl.glAttachShader(program, compile_shader(gl.GL_FRAGMENT_SHADER, fragment))
  gl.glBindAttribLocation(program, 0, "pos")
  gl.glLinkProgram(program)
  gl.glUseProgram(program)

  # Camera 0 puts every parallax layer at absolute canvas coordinates.
  for name, value in {"size": (width, height), "u_camera": (0.0, 0.0)}.items():
    gl.glUniform2f(gl.glGetUniformLocation(program, name), *value)
  for name, value in {"u_time": time, "u_still": time, "u_zoom": 1.0}.items():
    gl.glUniform1f(gl.glGetUniformLocation(program, name), value)

  texture = gl.glGenTextures(1)
  gl.glBindTexture(gl.GL_TEXTURE_2D, texture)
  # Float target: 8-bit output bands the dark fog gradients.
  gl.glTexImage2D(gl.GL_TEXTURE_2D, 0, gl.GL_RGBA32F, BLOCK, BLOCK, 0, gl.GL_RGBA, gl.GL_FLOAT, None)
  gl.glBindFramebuffer(gl.GL_FRAMEBUFFER, gl.glGenFramebuffers(1))
  gl.glFramebufferTexture2D(gl.GL_FRAMEBUFFER, gl.GL_COLOR_ATTACHMENT0, gl.GL_TEXTURE_2D, texture, 0)

  quad = np.array([-1, -1, 1, -1, -1, 1, 1, 1], dtype=np.float32)
  gl.glEnableVertexAttribArray(0)
  gl.glVertexAttribPointer(0, 2, gl.GL_FLOAT, False, 0, quad)
  return program


def render_block(program, width, height, x, y, w, h):
  gl.glUniform2f(gl.glGetUniformLocation(program, "u_v0"), x / width, y / height)
  gl.glUniform2f(gl.glGetUniformLocation(program, "u_v1"), (x + w) / width, (y + h) / height)
  gl.glViewport(0, 0, w, h)
  gl.glDrawArrays(gl.GL_TRIANGLE_STRIP, 0, 4)
  pixels = np.empty((h, w, 4), dtype=np.float32)
  gl.glReadPixels(0, 0, w, h, gl.GL_RGBA, gl.GL_FLOAT, pixels)
  return pixels


def blue_noise(rng, shape):
  # Laplacian of white noise keeps only pixel-scale grain; ranking makes it uniform again.
  white = rng.random(shape, np.float32)
  high = 4 * white - sum(np.roll(white, s, a) for a in (0, 1) for s in (1, -1))
  rank = np.empty(high.size, np.float32)
  rank[np.argsort(high, axis=None)] = (np.arange(high.size, dtype=np.float32) + 0.5) / high.size
  return rank.reshape(shape)


def quantize(block, rng):
  # Triangular dither below one 8-bit step: dark fog gradients otherwise
  # show as contour bands. Blue noise, since white noise clumps into streaks.
  noise = blue_noise(rng, block.shape) - blue_noise(rng, block.shape)
  return (block * 255 + noise).round().clip(0, 255).astype(np.uint8)


def bake(fragment, stars, width, height, times):
  program = build_program(fragment, width, height, float(np.mean(times)))
  time_uniform = gl.glGetUniformLocation(program, "u_time")
  # Soften the photo's grain and speckle: under near-black fog it reads as noise.
  stars = gaussian_filter(np.asarray(stars, np.float32) / 255, (STARS_BLUR, STARS_BLUR, 0), mode="wrap")
  out = np.empty((height, width, 3), dtype=np.uint8)
  rng = np.random.default_rng(0)

  for y in range(0, height, BLOCK):
    for x in range(0, width, BLOCK):
      w, h = min(BLOCK, width - x), min(BLOCK, height - y)
      # Mean of nearby moments: a single frozen frame shows the warp's thin
      # parallel ripples as stripes; in motion they read as flowing fog.
      realm = 0
      for time in times:
        gl.glUniform1f(time_uniform, time)
        realm = realm + render_block(program, width, height, x, y, w, h) / len(times)
      ys = np.arange(y, y + h) % stars.shape[0]
      xs = np.arange(x, x + w) % stars.shape[1]
      base = stars[ys][:, xs]
      # The shader writes premultiplied colour, the way driftwm blends it over swaybg.
      block = realm[..., :3] + base * (1 - realm[..., 3:4])
      out[y:y + h, x:x + w] = quantize(block, rng)
  return out


def cover(image, width, height):
  scale = max(width / image.width, height / image.height)
  resized = image.resize((round(image.width * scale), round(image.height * scale)), Image.LANCZOS)
  left = (resized.width - width) // 2
  top = (resized.height - height) // 2
  return resized.crop((left, top, left + width, top + height))


def save(pixels, path):
  if not path.endswith(".tif"):
    Image.fromarray(pixels).save(path)
    return

  height, width, _ = pixels.shape
  with tempfile.TemporaryDirectory(dir=os.path.expanduser("~/.cache")) as tmp:
    raw = os.path.join(tmp, "realm.raw")
    pixels.tofile(raw)
    subprocess.run(["vips", "rawload", raw, os.path.join(tmp, "realm.v"), str(width), str(height), "3"], check=True)
    subprocess.run(["vips", "tiffsave", os.path.join(tmp, "realm.v"), path, "--tile", "--pyramid", "--bigtiff",
                    "--compression", "deflate", "--tile-width", "256", "--tile-height", "256"], check=True)


def main():
  parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
  parser.add_argument("shader")
  parser.add_argument("stars")
  parser.add_argument("out")
  parser.add_argument("width", type=int)
  parser.add_argument("height", type=int)
  parser.add_argument("--time", type=float, default=0.0)
  parser.add_argument("--span", type=float, default=SPAN, help="seconds of motion averaged into the still")
  args = parser.parse_args()

  egl_context()
  with open(os.path.expanduser(args.shader)) as f:
    fragment = "#define BAKED\n" + f.read()
  stars = Image.open(args.stars).convert("RGB")
  if not args.out.endswith(".tif"):
    # A fixed wallpaper gets one stretched copy; tiling it leaves seams.
    stars = cover(stars, args.width, args.height)
  times = np.linspace(args.time - args.span / 2, args.time + args.span / 2, FRAMES if args.span else 1)
  save(bake(fragment, stars, args.width, args.height, times), args.out)
  print(args.out)


if __name__ == "__main__":
  main()
