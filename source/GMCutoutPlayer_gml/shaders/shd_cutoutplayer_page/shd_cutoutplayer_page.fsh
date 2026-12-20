// Copies a picture to the page, its colours multiplied by its alpha.
varying vec2 v_place;

void main()
{
    vec4 t = texture2D(gm_BaseTexture, v_place);
    gl_FragColor = vec4(t.rgb * t.a, t.a);
}
