// A shader of a game, to show that characters can be drawn with it.
varying vec2 v_place;
varying vec4 v_colour;

uniform vec4 u_cutout_tint;

void main()
{
    vec4 t = texture2D(gm_BaseTexture, v_place) * v_colour.a * u_cutout_tint.a;
    gl_FragColor = vec4(vec3(dot(t.rgb, vec3(0.3, 0.59, 0.11))), t.a);
}
