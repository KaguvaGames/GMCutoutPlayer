attribute vec2 in_Position;
attribute vec4 in_Colour;
attribute vec2 in_TextureCoord0;
attribute vec4 in_TextureCoord1;   // place of the mask on its page, and 1 when there is a mask

varying vec2 v_place;
varying vec4 v_light;
varying vec3 v_mask;

uniform vec4 u_cutout_tint;

void main()
{
    gl_Position = gm_Matrices[MATRIX_WORLD_VIEW_PROJECTION] * vec4(in_Position, 0.0, 1.0);
    v_place = in_TextureCoord0;
    v_light = vec4(in_Colour.rgb * u_cutout_tint.rgb, 1.0) * (in_Colour.a * u_cutout_tint.a);
    v_mask = in_TextureCoord1.xyz;
}
