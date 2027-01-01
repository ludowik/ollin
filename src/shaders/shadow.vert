// The solids as the lamp sees them, for their depth alone. Same attributes, at the same places, as lit.vert.

layout(location = 0) in vec3 vertexPosition;
layout(location = 1) in vec2 vertexTexCoord;
layout(location = 2) in vec3 vertexNormal;
layout(location = 3) in vec4 vertexColor;
layout(location = 9) in mat4 instanceTransform;
layout(location = 13) in vec4 instanceColor;
layout(location = 14) in vec3 instanceTile;
uniform mat4 mvp;
out vec2 fragTexCoord;
flat out float fragTile;

void main() {
    vec3 n = transpose(inverse(mat3(instanceTransform))) * vertexNormal;
    float up = normalize(n).y;
    fragTexCoord = vertexTexCoord;
    fragTile = up > 0.5 ? instanceTile.x : up < -0.5 ? instanceTile.z : instanceTile.y;
    gl_Position = mvp * instanceTransform * vec4(vertexPosition, 1.0);
    // What stands before even that is pressed against the edge, and still throws its shadow. Each corner is pressed by
    // itself, which would bend a solid that has others inside: lamp_view leaves room for the large ones.
    gl_Position.z = max(gl_Position.z, -1.0);
    // What lets the light through throws none.
    if (instanceColor.a * vertexColor.a < 0.98)
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
}
