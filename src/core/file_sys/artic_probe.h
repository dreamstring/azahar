#pragma once

#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>

namespace ArticProbe {
using Clock = std::chrono::steady_clock;
inline const char* const path = std::getenv("AZAHAR_ARTIC_TRACE");
inline const bool enabled = path && *path;
inline const bool prefetch = [] {
    const char* mode = std::getenv("AZAHAR_ARTIC_PREFETCH");
    return !mode || std::strcmp(mode, "0") != 0;
}();
inline long long Elapsed(Clock::time_point start) {
    return std::chrono::duration_cast<std::chrono::microseconds>(Clock::now() - start).count();
}
// Every event uses the same wall-clock epoch as the external phase markers.
// Read durations use a monotonic clock. One buffered stream serves all readers.
inline void Record(const char* event, int handle, size_t offset, size_t bytes, long long us = 0) {
    if (!enabled)
        return;
    static std::mutex mutex;
    std::lock_guard guard(mutex);
    static FILE* file = std::fopen(path, "wb");
    if (!file)
        return;
    const auto now = std::chrono::system_clock::now();
    const auto stamp = std::chrono::duration_cast<std::chrono::microseconds>(
        now.time_since_epoch()).count();
    std::fprintf(file, "%lld,%s,%d,%zu,%zu,%lld\n", static_cast<long long>(stamp),
                 event, handle, offset, bytes, us);
    static auto flushed = Clock::now();
    if (Elapsed(flushed) >= 500000) {
        std::fflush(file);
        flushed = Clock::now();
    }
}
} // namespace ArticProbe
