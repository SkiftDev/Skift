#ifndef LARRBI_LOCK_FREE_PCM_RING_H
#define LARRBI_LOCK_FREE_PCM_RING_H

#include <algorithm>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <vector>

namespace skift::audio {

/// Lock-free single-producer / single-consumer (SPSC) integer PCM byte ring buffer.
///
/// Transfers raw decoded integer PCM frames straight from the audio decoder
/// (or Media3 ExoPlayer tap) to the 80-URB isochronous USB packetizer with
/// zero locks, zero heap allocations in the hot path, and zero floating-point
/// conversions.
class LockFreePcmRing {
public:
    /// Default 512 KiB power-of-two capacity (~170 ms at 384 kHz / 32-bit stereo,
    /// ~2.9 s at 44.1 kHz / 16-bit stereo).
    static constexpr size_t kDefaultCapacityBytes = 512u * 1024u;

    explicit LockFreePcmRing(size_t capacity_power_of_two = kDefaultCapacityBytes)
        : capacity_(roundUpPowerOfTwo(capacity_power_of_two)),
          mask_(capacity_ - 1u),
          storage_(capacity_, 0u) {}

    size_t capacity() const { return capacity_; }

    size_t availableRead() const {
        const size_t w = write_pos_.load(std::memory_order_acquire);
        const size_t r = read_pos_.load(std::memory_order_relaxed);
        return w - r;
    }

    size_t availableWrite() const {
        const size_t w = write_pos_.load(std::memory_order_relaxed);
        const size_t r = read_pos_.load(std::memory_order_acquire);
        return capacity_ - (w - r);
    }

    /// Producer thread: writes up to `len` raw PCM bytes without blocking.
    /// Returns the number of bytes actually written.
    size_t write(const uint8_t* src, size_t len) {
        if (!src || len == 0) return 0;

        const size_t w = write_pos_.load(std::memory_order_relaxed);
        const size_t r = read_pos_.load(std::memory_order_acquire);
        const size_t free_bytes = capacity_ - (w - r);
        const size_t to_write = std::min(len, free_bytes);
        if (to_write == 0) return 0;

        const size_t start_idx = w & mask_;
        const size_t first_chunk = std::min(to_write, capacity_ - start_idx);
        std::memcpy(storage_.data() + start_idx, src, first_chunk);

        const size_t second_chunk = to_write - first_chunk;
        if (second_chunk > 0) {
            std::memcpy(storage_.data(), src + first_chunk, second_chunk);
        }

        write_pos_.store(w + to_write, std::memory_order_release);
        return to_write;
    }

    /// Consumer thread: reads up to `len` raw PCM bytes without blocking.
    /// Returns the number of bytes actually read.
    size_t read(uint8_t* dst, size_t len) {
        if (!dst || len == 0) return 0;

        const size_t w = write_pos_.load(std::memory_order_acquire);
        const size_t r = read_pos_.load(std::memory_order_relaxed);
        const size_t avail = w - r;
        const size_t to_read = std::min(len, avail);
        if (to_read == 0) return 0;

        const size_t start_idx = r & mask_;
        const size_t first_chunk = std::min(to_read, capacity_ - start_idx);
        std::memcpy(dst, storage_.data() + start_idx, first_chunk);

        const size_t second_chunk = to_read - first_chunk;
        if (second_chunk > 0) {
            std::memcpy(dst + first_chunk, storage_.data(), second_chunk);
        }

        read_pos_.store(r + to_read, std::memory_order_release);
        return to_read;
    }

    /// Consumer/control path: resets read/write positions when stopped or flushed.
    void clear() {
        const size_t w = write_pos_.load(std::memory_order_acquire);
        read_pos_.store(w, std::memory_order_release);
    }

    void recordUnderrun() {
        underrun_count_.fetch_add(1u, std::memory_order_relaxed);
    }

    uint64_t underrunCount() const {
        return underrun_count_.load(std::memory_order_relaxed);
    }

    void resetUnderrunCount() {
        underrun_count_.store(0u, std::memory_order_relaxed);
    }

private:
    static size_t roundUpPowerOfTwo(size_t value) {
        if (value < 4096u) return 4096u;
        size_t p = 1u;
        while (p < value && p < (size_t(1u) << 28)) {
            p <<= 1u;
        }
        return p;
    }

    const size_t capacity_;
    const size_t mask_;
    std::vector<uint8_t> storage_;

    alignas(64) std::atomic<size_t> write_pos_{0};
    alignas(64) std::atomic<size_t> read_pos_{0};
    std::atomic<uint64_t> underrun_count_{0};
};

}  // namespace skift::audio

#endif  // LARRBI_LOCK_FREE_PCM_RING_H
