#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  vec2 cursorPosition;
  vec2 screenSize;
  float spotlightRadius;
  float edgeSoftness;
  vec4 dimColor;
};

void main() {
  vec2 pixelPosition = qt_TexCoord0 * screenSize;
  float distanceFromCursor = length(pixelPosition - cursorPosition);
  float dimAmount = smoothstep(
    spotlightRadius - edgeSoftness,
    spotlightRadius,
    distanceFromCursor
  );
  float alpha = dimColor.a * dimAmount;
  fragColor = vec4(dimColor.rgb * alpha, alpha) * qt_Opacity;
}
