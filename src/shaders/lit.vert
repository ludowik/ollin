// Vertex stage of the lit, instanced 3D shader. The "#version" line is NOT here: it depends on
// the target (300 es under emscripten, 330 elsewhere) and is prepended by load_shader.

out vec3 fragPosition;
out vec2 fragTexCoord;
out vec4 fragColor;
out vec3 fragNormal;
flat out vec3 fragTile;

void main() {
    vec4 wp = instanceTransform * vec4(vertexPosition, 1.0);
    fragPosition = wp.xyz;
    fragTexCoord = vertexTexCoord;
    fragColor = instanceColor * vertexColor;
    fragTile = instanceTile;
    fragNormal = normal_placed();
    gl_Position = mvp * wp;
}
