#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(binding = 1) uniform sampler2D source;

layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  float pixelCellSize;
  vec2 sourceSizePixels;
  vec4 safeArea;
  int effectMode;
};

float cellHash(vec2 cell) {
  return fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
}

bool inSource(vec2 pixel) {
  return pixel.x >= 0.0 && pixel.y >= 0.0
    && pixel.x < sourceSizePixels.x && pixel.y < sourceSizePixels.y;
}

vec2 candidateForSide(int side, vec2 center) {
  if (side == 0)
    return vec2(floor(safeArea.x) - 1.0, floor(center.y));
  if (side == 1)
    return vec2(ceil(safeArea.x + safeArea.z), floor(center.y));
  if (side == 2)
    return vec2(floor(center.x), floor(safeArea.y) - 1.0);
  return vec2(floor(center.x), ceil(safeArea.y + safeArea.w));
}

void main() {
  if (effectMode == 0) {
    vec4 pixel = texture(source, qt_TexCoord0);
    fragColor = vec4(vec3(1.0) - pixel.rgb, pixel.a) * qt_Opacity;
    return;
  }

  vec2 localPixel = qt_TexCoord0 * safeArea.zw;
  vec2 cell = floor(localPixel / pixelCellSize);
  vec2 cellCenter = safeArea.xy + (cell + vec2(0.5)) * pixelCellSize;
  int firstSide = int(floor(cellHash(cell) * 4.0));
  vec4 result = vec4(0.12 + cellHash(cell + vec2(5.0)) * 0.28,
                     0.12 + cellHash(cell + vec2(17.0)) * 0.28,
                     0.12 + cellHash(cell + vec2(31.0)) * 0.28, 1.0);
  bool found = false;

  for (int attempt = 0; attempt < 4; ++attempt) {
    int side = firstSide + attempt;
    if (side >= 4)
      side -= 4;
    vec2 candidate = candidateForSide(side, cellCenter);
    if (!found && inSource(candidate)) {
      result = texture(source, (candidate + vec2(0.5)) / sourceSizePixels);
      found = true;
    }
  }

  fragColor = vec4(result.rgb, 1.0) * qt_Opacity;
}
