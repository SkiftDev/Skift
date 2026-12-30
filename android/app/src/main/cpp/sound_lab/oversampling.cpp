#include "oversampling.h"

namespace soundlab {
HalfBand::HalfBand() {
    // Four-term Blackman-Harris window. Normalize each phase for exact DC.
    double sum=0;
    for (int i=0; i<delay; ++i) {
        const int n=2*i+1-delay;
        const double x=pi*n/delay;
        const double window=0.35875+0.48829*std::cos(x)+0.14128*std::cos(2*x)
                            +0.01168*std::cos(3*x);
        odd[i]=window*std::sin(pi*n/2)/(pi*n);
        sum+=odd[i];
    }
    for (double& x : odd) x*=0.5/sum;
}
Complex HalfBand::response(double w) const {
    double a=0.5;
    for (int i=0; i<delay/2; ++i) a+=2*odd[i]*std::cos(w*(delay-2*i-1));
    return a*std::polar(1.0,-w*delay);
}
Stereo RateState::Ring::dot(const HalfBand& h) const noexcept {
    Stereo sum;
    for (int i=0; i<HalfBand::delay/2; ++i) {
        Stereo a=get(i), b=get(HalfBand::delay-1-i);
        sum.left+=h.odd[i]*(a.left+b.left);
        sum.right+=h.odd[i]*(a.right+b.right);
    }
    return sum;
}
}
