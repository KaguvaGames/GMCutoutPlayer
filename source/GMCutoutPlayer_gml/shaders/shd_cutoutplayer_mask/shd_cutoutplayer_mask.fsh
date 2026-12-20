varying vec2 v_place;
varying vec4 v_light;
varying vec3 v_mask;

uniform sampler2D u_cutout_mask;

void main()
{
    float cover = mix(1.0, texture2D(u_cutout_mask, v_mask.xy).a, v_mask.z);
    gl_FragColor = texture2D(gm_BaseTexture, v_place) * v_light * cover;
}
