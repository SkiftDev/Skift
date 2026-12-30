#include "pcm.h"
#include <algorithm>
#include <cstring>

namespace soundlab {
double Pcm::read(const uint8_t* src,int fmt) noexcept {
    if (fmt==5) {
        float v;
        std::memcpy(&v,src,sizeof(v));
        return clean(double(v));
    }
    if (fmt==1) return (int(*src)-128)/128.;
    const int n=bytes(fmt);
    uint32_t u=0;
    for (int i=0;i<n;++i) u=(u<<8)|src[fmt>0?n-1-i:i];
    const uint32_t high=uint32_t(1)<<(8*n-1);
    return (double(u^high)-high)/high;
}
double Pcm::noise(int ch) noexcept {
    uint32_t& x=rng[ch];
    x^=x<<13; x^=x>>17; x^=x<<5;
    return x/4294967296.;
}
void Pcm::write(uint8_t* dst,int fmt,double x,int ch,Dither dither) noexcept {
    if (fmt==5) {
        const float v=float(std::clamp(clean(x),-1.0,1.0));
        std::memcpy(dst,&v,sizeof(v));
        return;
    }
    const int n=bytes(fmt);
    const double scale=uint32_t(1)<<(8*n-1);
    double sample=std::clamp(clean(x),-1.,1.)*scale;
    if (n==2 && dither==Dither::Shaped) sample-=0.8*errors[ch];
    double tpdf=0;
    if (n==2 && dither!=Dither::Off) {
        const double a=noise(ch);
        tpdf=a-noise(ch);
    }
    const auto quant=std::clamp(std::nearbyint(sample+tpdf),-scale,scale-1);
    errors[ch]=(n==2 && dither==Dither::Shaped)?std::clamp(quant-sample,-1.5,1.5):0.;
    uint32_t bits=uint32_t(int32_t(quant));
    for (int i=0;i<n;++i) dst[fmt>0?i:n-1-i]=uint8_t(bits>>(8*i));
}
void Stream::process(const uint8_t* src,int fmt,int channels,uint8_t* dst,int out,
                     int frames,Dither dither,const int* mapping,int mapped) noexcept {
    const int width=Pcm::bytes(fmt), step=Pcm::bytes(out);
    const int n=mapping ? mapped : channels;
    while (frames>0) {
        const int size=std::min(chunk,frames);
        for (int i=0;i<size;++i) {
            if (!src) { l[i]=r[i]=0; continue; }
            auto read=[&](int ch) { return Pcm::read(src+width*(mapping?mapping[ch]:ch),fmt); };
            l[i]=read(0); r[i]=n==1?l[i]:read(1);
            if (n>2) {
                // Android interleaved order: FL, FR, FC, LFE, surround pairs.
                const double center=read(2)*0.7071067811865476+(n>3?read(3)*0.5:0);
                l[i]+=center; r[i]+=center;
                for (int j=4;j<n;++j) (j&1?r[i]:l[i])+=read(j)*0.5;
            }
            src+=channels*width;
        }
        engine.process(l,r,size,trace);
        for (int i=0;i<size;++i) {
            pcm.write(dst,out,l[i],0,dither);
            pcm.write(dst+step,out,r[i],1,dither);
            dst+=2*step;
        }
        frames-=size;
    }
}
}
