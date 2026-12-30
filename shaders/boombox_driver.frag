#version 460 core
#include <flutter/runtime_effect.glsl>

uniform float uTravel;
uniform float uLight;
uniform vec3 uLamp;
out vec4 fragColor;

// Section through a moving-coil driver, in local deck units. The basket
// stays fixed. Surround geometry compresses as the diaphragm comes forward.
void main() {
    vec2 p = FlutterFragCoord().xy - vec2(59.);
    float r = length(p);
    vec2 n = p / max(r,.001);
    float sun = dot(n,vec2(-.48,-.877));
    float side = dot(n,vec2(.95,-.312));
    float cap = 15.2 + 5.2*uTravel;
    float lip = 38.2 + 4.6*uTravel;
    vec3 ember = uLamp * uLamp;
    vec3 copper = mix(uLamp, vec3(1.), .08);
    float light = .21 + .79*uLight;
    vec3 col;
    if (r > 48.5) {
        // Recessed outer gasket and illuminated gap beneath the fixed rim.
        float metal = .36 + .29*sun + .25*side*side;
        col = vec3(.115,.10,.12) * metal;
        col += copper * smoothstep(53.4,54.6,r) * metal;
        col += ember * light * exp(-.56*abs(r-50.8));
        col += mix(ember,copper,uLight) * (.52+uLight) *
            (1.-smoothstep(.63,1.05,abs(r-50.8)));
    } else if (r > lip) {
        float t = (r-lip)/(48.5-lip);
        float slope = (t-.5)*2.;
        float diffuse = clamp(.46+.42*sun*slope-.38*slope*slope,.0,1.);
        float specOffset = slope-.48*sun;
        float spec = exp(-38.*specOffset*specOffset);
        col = vec3(.033,.029,.045) + vec3(.19,.18,.20)*diffuse;
        col += vec3(.34,.31,.29)*spec*(.58+.42*abs(sun));
        col += ember*light*(.48*t*t+.14*(1.-t));
    } else if (r > cap) {
        // Concentric reinforcing ribs move with the cone, between its two seats.
        float t = (r-cap)/(lip-cap);
        float rib = 6.2831853*(t*8.-.14);
        float weave = sin((p.x+p.y)*4.7)*sin((p.x-p.y)*4.7);
        float highlight = max(.0,-sun*.72+.26*side);
        float sheen = .16+.19*highlight+.17*uTravel;
        float value = .032 + sheen*(.62+.26*cos(rib)+.13*sin(rib)*sun)
            + .018*weave;
        col = vec3(.87,.88,1.) * value * (.52+.48*sin(3.14159*t));
        col += ember*light*(.52*exp(-5.*t)+.34*exp(-9.*(1.-t)));
        col += copper*(.12+.22*highlight)*exp(-3.8*(lip-r));
    } else {
        // Formed black titanium dust cap with a rounded shoulder.
        float t = r/cap;
        vec2 spot = p/cap+vec2(.32,.46);
        float gloss = exp(-8.*dot(spot,spot));
        float t2 = t*t;
        float t4 = t2*t2;
        col = vec3(.052,.047,.065)+vec3(.32,.30,.29)*gloss;
        col += vec3(.14,.13,.16)*(t4*t)*(sun+.95);
        col += ember*light*.4*(t4*t4);
    }
    float ring = abs(r-cap);
    col += mix(ember,copper,uLight)*(.8+.5*uLight)*(1.-smoothstep(.45,1.,ring));
    col += copper*(.76+.24*sun)*(1.-smoothstep(.13,.55,abs(r-cap+1.7)));
    col += ember*light*.26*exp(-.48*ring);
    fragColor = vec4(clamp(col,0.,1.),1.);
}
