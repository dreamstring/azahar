#pragma once

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <mutex>
#include <string>
#include <system_error>
#include <thread>
#include <utility>
#include <vector>

namespace ArticProbe {
using Clock = std::chrono::steady_clock;
inline const bool prefetch = [] {
    const char* mode = std::getenv("AZAHAR_ARTIC_PREFETCH");
    return !mode || std::strcmp(mode, "0") != 0;
}();

inline long long Elapsed(Clock::time_point start) {
    return std::chrono::duration_cast<std::chrono::microseconds>(Clock::now() - start).count();
}

class Trace {
public:
    ~Trace() {
        Stop();
    }

    bool Enabled() const {
        return enabled.load(std::memory_order_relaxed);
    }

    bool Start(const std::string& directory, bool configured) {
        if (worker.joinable())
            return false;
        const char* override_path = std::getenv("AZAHAR_ARTIC_TRACE");
        if (override_path ? !*override_path || std::strcmp(override_path, "0") == 0
                          : !configured)
            return false;
        const auto folder = std::filesystem::u8path(directory);
        std::error_code error;
        if (!override_path)
            std::filesystem::create_directories(folder, error);
        if (error)
            return false;
        const auto path = override_path ? std::filesystem::u8path(override_path)
                                        : folder / ("artic-" + std::to_string(Timestamp()) + ".csv");
        std::ofstream output(path, std::ios::binary);
        if (!output)
            return false;

        stopping = false;
        try {
            queue.reserve(capacity);
            std::vector<Event> batch;
            batch.reserve(capacity);
            worker = std::thread([this, output = std::move(output), batch = std::move(batch)]() mutable {
                Write(output, batch);
            });
        } catch (const std::exception&) {
            return false;
        }
        enabled.store(true, std::memory_order_relaxed);
        return true;
    }

    void Stop() {
        if (!worker.joinable())
            return;
        {
            std::lock_guard lock(mutex);
            enabled.store(false, std::memory_order_relaxed);
            stopping = true;
        }
        wake.notify_one();
        worker.join();
    }

    // Event names are static strings. The producer never formats or writes CSV.
    void Record(const char* name, int handle, size_t offset, size_t bytes, long long duration) {
        if (!Enabled())
            return;
        std::lock_guard lock(mutex);
        if (!Enabled())
            return;
        if (queue.size() == capacity) {
            ++dropped;
            return;
        }
        queue.push_back({Timestamp(), name, handle, offset, bytes, duration});
    }

private:
    using WallClock = std::chrono::system_clock;
    static long long Timestamp() {
        return std::chrono::duration_cast<std::chrono::microseconds>(
                   WallClock::now().time_since_epoch()).count();
    }

    struct Event {
        long long stamp;
        const char* name;
        int handle;
        size_t offset;
        size_t bytes;
        long long duration;
    };

    void Write(std::ofstream& output, std::vector<Event>& batch) {
        for (;;) {
            size_t lost;
            bool finished;
            {
                std::unique_lock lock(mutex);
                wake.wait_for(lock, std::chrono::milliseconds(250), [this] { return stopping; });
                batch.swap(queue);
                lost = std::exchange(dropped, 0);
                finished = stopping;
            }
            for (const auto& row : batch) {
                output << row.stamp << ',' << row.name << ',' << row.handle << ',' << row.offset
                       << ',' << row.bytes << ',' << row.duration << '\n';
            }
            if (lost)
                output << Timestamp() << ",trace_dropped,-1,0," << lost << ",0\n";
            if (!batch.empty() || lost)
                output.flush();
            batch.clear();
            if (finished)
                return;
        }
    }

    static constexpr size_t capacity = 4096;
    std::atomic<bool> enabled{false};
    std::mutex mutex;
    std::condition_variable wake;
    std::thread worker;
    std::vector<Event> queue;
    size_t dropped = 0;
    bool stopping = false;
};

inline Trace trace;
inline bool Start(const std::string& directory, bool configured) {
    return trace.Start(directory, configured);
}
inline void Stop() {
    trace.Stop();
}
inline bool Enabled() {
    return trace.Enabled();
}
inline void Record(const char* event, int handle, size_t offset, size_t bytes, long long us = 0) {
    trace.Record(event, handle, offset, bytes, us);
}
} // namespace ArticProbe
