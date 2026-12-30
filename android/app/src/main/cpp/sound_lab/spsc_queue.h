#pragma once
#include <array>
#include <atomic>
#include <cstdint>

namespace soundlab {
static_assert(std::atomic<uint32_t>::is_always_lock_free);
template<unsigned N>
class SlotQueue {
    static_assert((N & (N-1)) == 0);
    std::array<unsigned, N> slots{};
    alignas(64) std::atomic<uint32_t> head{0};
    alignas(64) std::atomic<uint32_t> tail{0};
public:
    // Each pool index exists in exactly one queue or one owner at a time.
    void push(unsigned index) noexcept {
        auto pos = head.load(std::memory_order_relaxed);
        slots[pos & (N-1)] = index;
        head.store(pos+1, std::memory_order_release);
    }
    bool pop(unsigned& index) noexcept {
        auto pos = tail.load(std::memory_order_relaxed);
        if (pos == head.load(std::memory_order_acquire)) return false;
        index = slots[pos & (N-1)];
        tail.store(pos+1, std::memory_order_release);
        return true;
    }
};
}
