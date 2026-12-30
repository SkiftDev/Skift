#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uBass;
uniform float uTilt;
out vec4 fragColor;

// Anisotropic GGX for the horizontal mill grain. The plate is a shallow
// convex surface under a strip light and two orange driver rims.
float hash(vec2 p) {
    vec3 q = fract(p.xyx * vec3(.1031,.11369,.13787));
    q += dot(q, q.yzx + 19.19);
    return fract((q.x + q.y) * q.z);
}

vec3 lobe(vec3 n, vec3 l, vec3 f0) {
    vec3 v = vec3(0., 0., 1.);
    vec3 h = normalize(l + v);
    vec3 tangent = normalize(vec3(n.z, 0., -n.x));
    vec3 bitangent = cross(n,tangent);
    float nl = max(.001,dot(n,l));
    float nv = max(.001,n.z);
    vec3 a = vec3(dot(tangent,h)/.42, dot(bitangent,h)/.17, dot(n,h));
    float d = 1. / (3.14159 * .42 * .17 * pow(dot(a,a),2.));
    float g = nl * nv / ((.8*nl+.2)*(.8*nv+.2));
    vec3 f = f0 + (1.-f0)*pow(1.-max(0.,h.z),5.);
    return f*d*g/(4.*nv);
}

void main() {
    vec2 px = FlutterFragCoord().xy;
    vec2 uv = px/uSize;
    vec2 p = uv*2.-1.;
    float grain = hash(floor(px*vec2(.034,3.))) - .5;
    float micro = hash(floor(px*2.)) - .5;
    vec2 edge = min(px,uSize-px);
    vec2 bevel = 1.-smoothstep(vec2(4.),vec2(9.),edge);
    vec3 n = normalize(vec3(p*vec2(.23,.12) + sign(p)*bevel*.35 +
                    vec2(.02*micro,grain*.056 + uTilt*.16),1.));
    vec3 metal = vec3(.76,.52,.39);
    vec3 key = normalize(vec3(-.21 + .44*uTilt, -.23, 1.));
    vec3 rgb = metal*(.43-.11*p.y+grain*.11+micro*.046)
        + .46*lobe(n,key,metal)
        + .16*lobe(n,normalize(vec3(.7,.4,1.)),vec3(.85,.78,.79));
    float rim = abs(length(vec2(abs(px.x-uSize.x*.5)-115.,px.y-65.))-57.);
    rgb *= .68+.32*smoothstep(0.,12.,rim);
    rgb += vec3(1.,.22,.055)*(.11+.42*uBass)*exp(-.085*rim);
    fragColor = vec4(sqrt(clamp(rgb,0.,1.)),1.);
}
