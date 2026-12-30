#pragma once
#include "render_plan.h"
#include "effects.h"
#include "spsc_queue.h"
#include <memory>
#include <vector>

namespace soundlab {
// One service control producer and one render consumer per player.
class Engine {
    static constexpr unsigned capacity = 8, none = 15;
    std::array<std::unique_ptr<Plan>, capacity> pool{};
    std::unique_ptr<EffectsRack> rack;
    int fadeIn = 0;
    SlotQueue<capacity> ready, retired;
    unsigned freeSlots[capacity]{}, freeCount = 0;
    uint64_t latest = 0;
    int rate, fadeLength;
    std::vector<double> weights;
    std::atomic<uint32_t> snapshot{0};
    std::atomic<uint32_t> curveGeneration{1};
    std::atomic<uint32_t> invalidBlocks{0};
    unsigned current = 0, incoming = none, pending = none;
    int position = 0;
    void receive() noexcept;
    void publish() noexcept;
public:
    Engine(int sampleRate, const Parameters& initial, uint64_t revision = 1, bool playback = false);
    bool protectPcm = false;
    int latency() const noexcept {
        return rack ? rack->limiter.latency() +
            (protectPcm ? rack->headroom.latency() + rack->guard.latency() : 0) : 0;
    }
    Meter meter(unsigned queuedFrames = 0) const noexcept { return rack ? rack->meter.read(queuedFrames) : Meter{}; }
    Result submit(const Parameters&, uint64_t revision);
    Status status() const;
    uint32_t nonFiniteBlocks() const noexcept { return invalidBlocks.load(std::memory_order_relaxed); }
    uint32_t curveVersion() const { return curveGeneration.load(std::memory_order_acquire); }
    void curve(double* leftDb, double* rightDb, int points, Status* measured = nullptr) const;
    Complex response(double hz, int channel = 0) const;

    // Render only. Arbitrary frame count, two disjoint planar double buffers.
    void process(double* left, double* right, int frames, GainTrace* trace = nullptr) noexcept;
    void reset() noexcept;
};
} // namespace soundlab
