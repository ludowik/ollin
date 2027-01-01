// The depth of the solids seen from the lamp: nothing to write, but the holes of a pierced tile let the light through.

in vec2 fragTexCoord;
flat in float fragTile;
uniform sampler2D texture0;
uniform vec2 atlasGrid;
uniform float uFlipV;

void main() {
    if (fragTile >= 0.0) {
        vec2 cell = vec2(mod(fragTile, atlasGrid.x), floor(fragTile / atlasGrid.x));
        vec2 at = (cell + clamp(fract(fragTexCoord), 0.002, 0.998)) / atlasGrid;
        if (texture(texture0, vec2(at.x, abs(uFlipV - at.y))).a < 0.5)
            discard;
    }
}
