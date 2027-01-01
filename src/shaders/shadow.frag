// The depth of the solids seen from the lamp: nothing to write, but the holes of a texture let the light through.

in vec2 fragTexCoord;
flat in float fragTile;
uniform sampler2D texture0;
uniform vec2 atlasGrid;
uniform float uFlipV;

void main() {
    vec2 at = fragTile >= 0.0 ? tile_at(fragTile, fract(fragTexCoord), atlasGrid) : fragTexCoord;
    if (texture(texture0, vec2(at.x, abs(uFlipV - at.y))).a < 0.5)
        discard;
}
