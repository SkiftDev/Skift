#pragma once
#include "engine.h"

namespace soundlab {
// Signed byte widths for integer PCM (negative for big endian), 5 for float32.
enum class Dither { Off, Tpdf, Shaped };
class Pcm {
    uint32_t rng[2]{0x7f4a7c15,0x9e3779b9};
    double errors[2]{};
    double noise(int ch) noexcept;
public:
    static int bytes(int format) noexcept { return format==5?4:std::abs(format); }
    static double read(const uint8_t* src,int format) noexcept;
    void write(uint8_t* dst,int format,double x,int ch,Dither dither) noexcept;
};
struct Stream {
    static constexpr int chunk=512;
    Engine engine;
    Pcm pcm;
    GainTrace* trace = nullptr;
    double l[chunk]{},r[chunk]{};
    explicit Stream(int rate,const Parameters& p):engine(rate,p,1,true) { engine.protectPcm = true; }
    void reset() noexcept { pcm=Pcm{}; engine.reset(); }
    void process(const uint8_t* src,int format,int channels,uint8_t* dst,int out,
                 int frames,Dither dither,const int* mapping=nullptr,int mapped=0) noexcept;
};
}
