#include "test.h"
#include <new>
#include <thread>
#ifdef _WIN32
#include <malloc.h>
#endif

namespace verify {
std::atomic<std::thread::id> rendering{std::thread::id{}};
void setRendering(bool active) noexcept {
    rendering.store(active ? std::this_thread::get_id() : std::thread::id{});
}
thread_local uint64_t calls = 0;
} // namespace verify

namespace {
bool checkingGuard = false;
unsigned interceptions = 0;
void guard() noexcept {
    if (verify::rendering.load() == std::this_thread::get_id()) {
        if (checkingGuard) { ++interceptions; return; }
        std::abort();
    }
}
void* ordinary(std::size_t n) {
    guard();
    void* ptr = std::malloc(n ? n : 1);
    if (!ptr) throw std::bad_alloc();
    return ptr;
}
void* aligned(std::size_t n, std::align_val_t a) {
    guard();
#ifdef _WIN32
    void* p = _aligned_malloc(n ? n : 1, std::size_t(a));
    if (!p) throw std::bad_alloc();
#else
    void* p = nullptr;
    if (posix_memalign(&p, std::size_t(a), n ? n : 1)) throw std::bad_alloc();
#endif
    return p;
}
void releaseAligned(void* p) noexcept {
    guard();
#ifdef _WIN32
    _aligned_free(p);
#else
    std::free(p);
#endif
}
} // namespace

void* operator new(std::size_t n) { return ordinary(n); }
void* operator new[](std::size_t n) { return ordinary(n); }
void* operator new(std::size_t n, std::align_val_t a) { return aligned(n, a); }
void* operator new[](std::size_t n, std::align_val_t a) { return aligned(n, a); }
void operator delete(void* p) noexcept { guard(); std::free(p); }
void operator delete[](void* p) noexcept { guard(); std::free(p); }
void operator delete(void* p, std::size_t) noexcept { guard(); std::free(p); }
void operator delete[](void* p, std::size_t) noexcept { guard(); std::free(p); }
void operator delete(void* p, std::align_val_t) noexcept { releaseAligned(p); }
void operator delete[](void* p, std::align_val_t) noexcept { releaseAligned(p); }
void operator delete(void* p, std::size_t, std::align_val_t) noexcept { releaseAligned(p); }
void operator delete[](void* p, std::size_t, std::align_val_t) noexcept { releaseAligned(p); }

#ifdef WRAP_MALLOC
extern "C" {
void* __real_malloc(size_t);
void* __real_calloc(size_t, size_t);
void* __real_realloc(void*, size_t);
int __real_posix_memalign(void**, size_t, size_t);
void* __wrap_malloc(size_t n) { guard(); return __real_malloc(n); }
void* __wrap_calloc(size_t n, size_t s) { guard(); return __real_calloc(n, s); }
void* __wrap_realloc(void* p, size_t n) { guard(); return __real_realloc(p, n); }
int __wrap_posix_memalign(void** p, size_t a, size_t n) { guard(); return __real_posix_memalign(p, a, n); }
}
#endif

namespace verify {
void allocations() {
    auto* volatile allocate = static_cast<void*(*)(std::size_t)>(&::operator new);
    checkingGuard = true;
    setRendering(true);
    void* a = allocate(8);
    CHECK(interceptions > 0);
    setRendering(false);
    checkingGuard = false;
    ::operator delete(a);

    Parameters p;
    p.mode = Mode::Parametric;
    p.dspBorderGain = false;
    p.user.count = p.correction.count = 64;
    for (int i = 0; i < 64; ++i) {
        const double hz = 25.0 * std::pow(780.0, i / 63.0);
        const double g = i % 2 ? 4.0 : -4.0;
        p.user.bands[i] = {Filter::PK, hz, g / 15.0, g, 2.0, Route::Stereo, true, false, uint32_t(i + 1)};
        p.correction.bands[i] = {Filter::PK, hz, 0.0, -g, 2.0, Route::Stereo, true, true, uint32_t(i + 1)};
    }
    Engine e(44100, p);
    double l[1024]{}, r[1024]{};
    l[0] = r[0] = 0.25;
    render(e, l, r, 1024);
    CHECK(std::abs(l[0] - 0.25) < 1e-9);
    for (int i = 0; i < 50; ++i) {
        p.bypass = (i % 5 == 4);
        CHECK(e.submit(p, i + 2) == Result::Accepted);
        render(e, l, r, 512);
        for (double x : l) CHECK(std::isfinite(x));
    }
}
} // namespace verify
