// What the solids come with, at the head of lit.vert and shadow.vert. The places are fixed: what is bound into a mesh for one
// shader serves the other (raylib/solids.cpp).

layout(location = 0) in vec3 vertexPosition;
layout(location = 1) in vec2 vertexTexCoord;
layout(location = 2) in vec3 vertexNormal;
layout(location = 3) in vec4 vertexColor;
layout(location = 9) in mat4 instanceTransform;
layout(location = 13) in vec4 instanceColor;
layout(location = 14) in vec3 instanceTile;
uniform mat4 mvp;

// Correct under a rotation or a non-uniform scale.
vec3 normal_placed() {
    return normalize(transpose(inverse(mat3(instanceTransform))) * vertexNormal);
}
