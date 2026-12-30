#include "render_plan.h"
#include <algorithm>

namespace soundlab {
namespace {
// Both twiddles and buffers are prepared on the control thread.
void transform(Complex* x, int n, const Complex* roots, bool inverse) noexcept {
    for (int i=1,j=0;i<n;++i) {
        int bit=n>>1;
        for (;j&bit;bit>>=1) j^=bit;
        j^=bit;
        if (i<j) std::swap(x[i],x[j]);
    }
    for (int length=2;length<=n;length*=2) {
        int half=length/2;
        for (int base=0;base<n;base+=length) {
            for (int j=0;j<half;++j) {
                Complex w=roots[j*(n/length)];
                Complex a=x[base+j], b=x[base+j+half]*(inverse?std::conj(w):w);
                x[base+j]=a+b;
                x[base+j+half]=a-b;
            }
        }
    }
    if (inverse) for (int i=0;i<n;++i) x[i]/=n;
}
struct SmoothMax {
    double sum=0, weighted=0;
    void add(double v) {
        const double v2=v*v, v4=v2*v2, weight=v4*v4;
        sum+=weight;
        weighted+=v*weight;
    }
    double value() const { return sum==0 ? 0 : weighted/sum; }
};
}
void Envelope::compile(const std::vector<Coeff>& sections,int rate) {
    if (sections.empty()) return;
    int n=65536;
    while (n<rate) n*=2;
    std::vector<Complex> signal(n), twiddles(n/2);
    for (int i=0;i<n/2;++i) twiddles[i]=std::polar(1.0,-2*pi*i/n);
    for (int i=0;i<=n/2;++i) {
        Complex z=i==n/2 ? Complex(-1,0) : twiddles[i];
        SmoothMax boost, cut;
        for (const auto& c:sections) {
            double v=std::log(std::abs(c.at(z)));
            if (v>0) boost.add(v); else cut.add(-v);
        }
        signal[i]=signal[(n-i)%n]=boost.value()-cut.value();
    }
    // Causal real cepstrum -> minimum phase spectrum -> impulse.
    transform(signal.data(),n,twiddles.data(),true);
    for (int i=1;i<n/2;++i) { signal[i]*=2; signal[n-i]=0; }
    transform(signal.data(),n,twiddles.data(),false);
    for (auto& v:signal) v=std::exp(v);
    transform(signal.data(),n,twiddles.data(),true);
    int length=n/2;
    double tail=0;
    while (length>block && (tail+=std::abs(signal[length-1].real()))<1e-8) --length;
    int parts=(length+block-1)/block;
    taps.resize(parts*block);
    for (int i=0;i<length;++i) taps[i]=signal[i].real();
    for (int i=0;i<size/2;++i) roots[i]=twiddles[i*(n/size)];
    kernel.resize(parts-1);
    delayLine.resize(parts-1);
    for (int i=1;i<parts;++i) {
        auto& k=kernel[i-1];
        for (int j=0;j<block;++j) k[j]=taps[i*block+j];
        transform(k.data(),size,roots.data(),false);
    }
}
double Envelope::tick(double x) noexcept {
    input[pos]=x;
    double y=output[pos];
    for (int j=0;j<block;++j) y+=input[(pos-j+block)%block]*taps[j];
    if (++pos==block) {
        pos=0;
        if (kernel.empty()) return y;
        auto& current=delayLine[slot];
        for (int j=0;j<block;++j) {
            current[j]=input[j];
            current[j+block]=0;
        }
        transform(current.data(),size,roots.data(),false);
        work.fill({});
        int index=slot;
        for (const auto& k:kernel) {
            const auto& data=delayLine[index];
            for (int j=0;j<size;++j) work[j]+=k[j]*data[j];
            if (--index<0) index=int(kernel.size())-1;
        }
        transform(work.data(),size,roots.data(),true);
        for (int j=0;j<block;++j) {
            output[j]=overlap[j]+work[j].real();
            overlap[j]=work[j+block].real();
        }
        if (++slot==int(kernel.size())) slot=0;
    }
    return y;
}
void Envelope::reset() noexcept {
    pos=slot=0;
    input.fill(0); overlap.fill(0); output.fill(0);
    for (auto& s:delayLine) s.fill({});
}
Complex Envelope::response(Complex z) const {
    if (taps.empty()) return 1;
    Complex sum=0;
    for (auto i=taps.rbegin();i!=taps.rend();++i) sum=sum*z+*i;
    return sum;
}
}
