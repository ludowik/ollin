// The solids as the lamp sees them, for their depth alone.

out vec2 fragTexCoord;
flat out float fragTile;

void main() {
    fragTexCoord = vertexTexCoord;
    fragTile = -1.0;
    // What lets the light through throws none.
    if (instanceColor.a * vertexColor.a < 0.98) {
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
        return;
    }
    if (instanceTile.x >= 0.0)
        fragTile = tile_of(instanceTile, normal_placed().y);
    gl_Position = mvp * (instanceTransform * vec4(vertexPosition, 1.0));
    // What stands before the field is pressed against its edge, and still throws its shadow. Each corner is pressed by itself,
    // which would bend a solid that has others inside: lamp_view (raylib/solids.cpp) leaves room for the large ones.
    gl_Position.z = max(gl_Position.z, -1.0);
}
