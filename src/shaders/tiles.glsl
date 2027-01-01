// The tiles of an atlas, for the solids and for the holes of their shadows, which must agree.

// Of the three tiles of a cube (top, sides, bottom), that of a face whose normal rises by `up`.
float tile_of(vec3 tiles, float up) {
    return up > 0.5 ? tiles.x : up < -0.5 ? tiles.z : tiles.y;
}

// Where `uv`, from 0 to 1 in the tile, is in an atlas of `grid` columns and rows. A slight inset avoids bleeding between tiles.
vec2 tile_at(float tile, vec2 uv, vec2 grid) {
    return (vec2(mod(tile, grid.x), floor(tile / grid.x)) + clamp(uv, 0.002, 0.998)) / grid;
}
