#pragma once
#include "test.h"

namespace verify {
// Independent test-only iterative radix-2 FFT.
inline std::vector<Complex> fft(const std::vector<double>& samples) {
    const int n=int(samples.size());
    CHECK(n>0 && (n&(n-1))==0);
    std::vector<Complex> v(n);
    unsigned bits=0;
    while ((1<<bits)<n) ++bits;
    for (int i=0;i<n;++i) {
        unsigned j=0;
        for (unsigned b=0;b<bits;++b) j=(j<<1)|((unsigned(i)>>b)&1);
        v[j]=samples[i];
    }
    for (int stride=1;stride<n;stride*=2) {
        for (int k=0;k<stride;++k) {
            const auto w=std::polar(1.,-pi*k/stride);
            for (int i=k;i<n;i+=2*stride) {
                const auto a=v[i], b=v[i+stride]*w;
                v[i]=a+b;
                v[i+stride]=a-b;
            }
        }
    }
    return v;
}
inline std::vector<double> impulse(Engine& e,int n,bool right=false) {
    std::vector<double> l(n),r(n);
    l[0]=r[0]=1;
    for (int i=0;i<n;i+=257) render(e,l.data()+i,r.data()+i,std::min(n-i,257));
    return right ? r : l;
}
inline Complex direct(const std::vector<double>& h,double f,int fs) {
    Complex v=0;
    const auto z=std::polar(1.,-2*pi*f/fs);
    for (auto it=h.rbegin();it!=h.rend();++it) v=v*z+*it;
    return v;
}
}
