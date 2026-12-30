#pragma once
#include "engine.h"
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <vector>

namespace verify {
using namespace soundlab;
#define CHECK(expr) do { if (!(expr)) { \
    std::fprintf(stderr,"FAIL %s:%d %s\n",__FILE__,__LINE__,#expr); std::abort(); \
} } while (0)
inline double db(double x) { return 20*std::log10(std::abs(x)); }
inline double db(Complex x) { return db(std::abs(x)); }
void setRendering(bool active) noexcept;
extern thread_local uint64_t calls;
inline void render(Engine& e,double* l,double* r,int n) {
    setRendering(true);
    e.process(l,r,n);
    setRendering(false);
    CHECK(e.nonFiniteBlocks()==0);
    ++calls;
}
void responses();
void stability();
void modulation();
void controls();
void allocations();
}
