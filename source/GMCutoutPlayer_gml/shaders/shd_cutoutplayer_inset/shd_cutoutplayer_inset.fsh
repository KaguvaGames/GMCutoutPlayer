// The lowest alpha at 32 places around each pixel, and of the passes before. Outside the picture the alpha is 0.
varying vec2 v_place;

uniform sampler2D u_image;
uniform vec2 u_at[32];
uniform vec4 u_size;    // size of the surface, size of the picture
uniform vec4 u_rect;    // place and size of the picture in its texture

void main()
{
    float low = texture2D(gm_BaseTexture, v_place).a;
    vec2 here = v_place * u_size.xy;
    for (int i = 0; i < 32; i++)
    {
        vec2 p = here + u_at[i];
        float inside = step(0.0, p.x) * step(0.0, p.y) * step(p.x, u_size.z) * step(p.y, u_size.w);
        low = min(low, texture2D(u_image, u_rect.xy + p / u_size.zw * u_rect.zw).a * inside);
    }
    gl_FragColor = vec4(1.0, 1.0, 1.0, low);
}
