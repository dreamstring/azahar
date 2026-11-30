#pragma once
#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <map>
#include <utility>

namespace FileSys {
struct ArticReadPlan {
    using Range = std::pair<size_t, size_t>;
    struct Edge {
        Range next{};
        unsigned confirmations{};
    };
    std::map<Range, Edge> edges;
    Range last{};
    static constexpr size_t minimum_lead = 64 * 1024;
    static constexpr size_t max_lead = 8 * 1024 * 1024;
    static constexpr size_t min_chunk = 32 * 1024;
    static constexpr size_t max_chunk = 256 * 1024;
    size_t consecutive{}, stream_bytes{}, ready_hits{}, recent_size{};
    size_t lead = minimum_lead;
    unsigned deadline_misses{}, retry_after{};

    void ResetStream() {
        last = {};
        consecutive = stream_bytes = ready_hits = recent_size = 0;
        lead = minimum_lead;
        deadline_misses = retry_after = 0;
    }

    size_t ChunkSize() const {
        // Keep each speculative request bounded, even after the window has grown.
        const size_t request_size = std::max(recent_size, std::min(last.second, max_chunk));
        const size_t rounded = (request_size + min_chunk - 1) / min_chunk * min_chunk;
        return std::clamp(rounded, min_chunk, max_chunk);
    }

    void Load(uint64_t title, bool update, size_t size) {
        const char* path = std::getenv("AZAHAR_ARTIC_HINTS");
        if (!path || !title) return;
        std::ifstream in(path);
        uint64_t id;
        unsigned role;
        Range a, b;
        while (edges.size() < 4096 && in >> id >> role >> a.first >> a.second >> b.first >> b.second) {
            if (id == title && role == unsigned(update) && a.first < size && b.first < size &&
                a.second && a.second <= size-a.first && b.second && b.second <= 512*1024 &&
                b.second <= size-b.first)
                edges[a] = {b, 2};
        }
    }
    Range Next(Range current, size_t size, bool ready, bool missed_prefetch, bool joined = false, bool timed_out = false) {
        const bool adjacent = last.second && last.first + last.second == current.first;
        if (last.second) {
            auto edge = edges.find(last);
            if (edge != edges.end() && edge->second.next == current)
                edge->second.confirmations = std::min(3u, edge->second.confirmations + 1);
            else if (edge != edges.end())
                edges.erase(edge);
        }
        if (!adjacent) {
            ResetStream();
        }
        ++consecutive;
        stream_bytes = std::min(max_lead, stream_bytes + std::min(current.second, max_lead));
        const size_t sample = std::min(current.second, max_chunk);
        recent_size = recent_size ? (3 * recent_size + sample + 3) / 4 : sample;
        const size_t floor = std::clamp(2 * recent_size, minimum_lead, 2 * max_chunk);
        lead = std::max(lead, floor);

        // Grow only when the game consumed prefetched data in time. A late
        // speculative request reduces the window but keeps sequential confidence.
        if (missed_prefetch && adjacent) {
            lead = std::max(floor, lead / 2);
            ready_hits = 0;
        } else if (adjacent && (ready || joined)) {
            // A successful join avoided a duplicate request but supplied less
            // lead than a demand that arrived after the data was already ready.
            ready_hits += ready ? 2 : 1;
            if (ready_hits >= 8) {
                lead = std::min(lead + std::max(floor, lead / 2), max_lead);
                ready_hits = 0;
            }
        } else {
            ready_hits = 0;
        }

        last = current;
        if (timed_out && ++deadline_misses >= 2) {
            retry_after = 8;
            deadline_misses = 0;
        } else if (ready || joined) {
            deadline_misses = 0;
        }
        if (retry_after) {
            --retry_after;
            return {};
        }
        auto edge = edges.find(current);
        if (edge != edges.end() && edge->second.confirmations >= 2)
            return edge->second.next;
        const auto end = current.first + current.second;
        if (consecutive < 3 || stream_bytes < 128 * 1024 || end >= size)
            return {};
        return {end, std::min(lead, size - end)};
    }
};
}
