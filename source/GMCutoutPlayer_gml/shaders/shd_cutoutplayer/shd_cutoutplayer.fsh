varying vec2 v_place;
varying vec4 v_light;

void main()
{
    gl_FragColor = texture2D(gm_BaseTexture, v_place) * v_light;
}
