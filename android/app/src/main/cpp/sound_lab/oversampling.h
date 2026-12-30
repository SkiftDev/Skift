#pragma once
#include "biquad.h"

namespace soundlab {
// 193-tap linear-phase half-band, nonzero center and odd taps only.
// Each converter delays 48 source frames. Reserve the same delay for 1x
// below the rate switch, so a live mode change is phase aligned.
struct HalfBand {
    static constexpr int delay=96;
    std::array<double,delay> odd{};
    HalfBand();
    Complex response(double w) const;
};
struct RateState {
    struct Ring {
        std::array<Stereo,HalfBand::delay> data{};
        int pos=0;
        void push(Stereo s) noexcept {
            if (--pos<0) pos=HalfBand::delay-1;
            data[pos]=s;
        }
        Stereo get(int age) const noexcept {
            int i=pos+age;
            return data[i<HalfBand::delay ? i : i-HalfBand::delay];
        }
        Stereo dot(const HalfBand&) const noexcept;
    };
    Ring input{}, odd{}, even{};
};
}
