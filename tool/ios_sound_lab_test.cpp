#include "../packages/just_audio/darwin/just_audio/Sources/just_audio/SkiftRender.hpp"
#include <cassert>
#include <cstdio>

using namespace soundlab;
constexpr int rate = 48000;
using Samples = std::vector<float>;

Samples run(Parameters p, double hz, double ratio = 1) {
    skift::Render dsp(rate,p);
    Samples out(2*rate);
    for (int i=0; i<rate; ++i)
        out[2*i] = out[2*i+1] = hz ? .05*std::sin(2*pi*hz*i/rate) : (i==0 ? .5 : 0.);
    for (int i=0; i<rate; i+=513)
        dsp.process(&out[2*i], &out[2*i+1], 2, std::min(513,rate-i),ratio);
    for (float sample : out) assert(std::isfinite(sample));
    return out;
}

double energy(const Samples& v, int channel=0, int from=rate/2, int to=rate) {
    double sum=0;
    for (int i=from; i<to; ++i) sum += v[2*i+channel]*v[2*i+channel];
    return sum;
}

int main() {
    Parameters p;
    for (double ratio : {.75,1.,1.25}) {
        auto v = run(p,440,ratio);
        int rises=0;
        for (int i=rate/2; i<rate; ++i)
            rises += v[2*i-2]<=0 && v[2*i]>0;
        std::printf("pitch %.2f -> %d Hz\n",ratio,2*rises);
        assert(std::abs(2*rises - ratio*440)<3);
    }
    auto flat = run(p,60);
    p.tone.bassNorm = .85;
    assert(energy(run(p,60)) > 2*energy(flat));
    p.bypass = true;
    assert(run(p,60)==flat);
    p = {};
    p.graphic.gains.fill(.6);
    assert(energy(run(p,1000)) > 1.2*energy(run({},1000)));
    p = {};
    p.effects.wet = .7;
    assert(energy(run(p,0),0,4000)>1e-8);
    p = {};
    p.effects.orbit = 1;
    auto orbit = run(p,440);
    auto diff = [&](int start) {
        return energy(orbit,0,start,start+4000)-energy(orbit,1,start,start+4000);
    };
    assert(diff(10000)*diff(34000)<0);
    skift::Render dsp(rate,{});
    Samples left(4000,.1f), right(4000,-.1f);
    p = {};
    p.effects.swap = true;
    assert(dsp.engine.submit(p,2)==Result::Accepted);
    dsp.process(left.data(),right.data(),1,4000,1);
    assert(left.back()<0 && right.back()>0);
    dsp.clear = true;
    dsp.process(left.data(),nullptr,1,4000,1);
    assert(std::isfinite(left.back()));
    std::puts("Sound Lab render tests passed");
}
