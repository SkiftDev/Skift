#pragma once
#include "../../../../../../android/app/src/main/cpp/sound_lab/engine.h"

namespace skift {
// Two alternating delay heads, one shared phase for both channels. Varying
// delay by 1-ratio samples per frame changes pitch without changing duration.
class Pitch {
    int span, cursor = 0;
    double phase = 0, mix = 0;
    std::vector<soundlab::Stereo> ring;
public:
    explicit Pitch(int rate) : span(rate / 20), ring(span + 4) {}
    void reset() {
        std::fill(ring.begin(), ring.end(), soundlab::Stereo{});
        phase = mix = 0;
    }
    void apply(double& l, double& r, double ratio) noexcept {
        ring[cursor] = {l,r};
        const int size = int(ring.size());
        mix = std::clamp(mix + (ratio == 1 ? -0.005 : 0.005), 0., 1.);
        if (mix > 0) {
            auto read = [&](double pos) {
                double delay = 1 + pos * span;
                int index = (cursor + size - int(delay)) % size;
                const auto& a = ring[index];
                const auto& b = ring[(index + size - 1) % size];
                double f = delay - int(delay);
                return soundlab::Stereo{a.left + f*(b.left-a.left), a.right + f*(b.right-a.right)};
            };
            auto a = read(phase), b = read(phase < .5 ? phase+.5 : phase-.5);
            double weight = .5 - .5 * std::cos(2 * soundlab::pi * phase);
            l += mix * (b.left + weight*(a.left-b.left) - l);
            r += mix * (b.right + weight*(a.right-b.right) - r);
            phase += (1 - ratio) / span;
            phase -= std::floor(phase);
        }
        cursor = (cursor + 1) % size;
    }
};

struct Render {
    soundlab::Engine engine;
    Pitch pitch;
    std::atomic<bool> clear{false};
    Render(int rate, const soundlab::Parameters& p) : engine(rate,p,1,true), pitch(rate) {}
    void process(float* left, float* right, int stride, int frames, double ratio) noexcept {
        if (clear.exchange(false)) { engine.reset(); pitch.reset(); }
        double l[256], r[256];
        for (int off=0; off<frames; off+=256) {
            int n = std::min(256,frames-off);
            for (int i=0; i<n; ++i) {
                int j = (off+i)*stride;
                l[i] = left[j];
                r[i] = right ? right[j] : l[i];
                pitch.apply(l[i],r[i],ratio);
            }
            engine.process(l,r,n);
            for (int i=0; i<n; ++i) {
                int j = (off+i)*stride;
                left[j] = float(right ? l[i] : (l[i]+r[i])*.5);
                if (right) right[j] = float(r[i]);
            }
        }
    }
};
}
