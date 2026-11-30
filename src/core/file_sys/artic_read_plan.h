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
    static constexpr size_t initial_lead = 64 * 1024;
    static constexpr size_t max_lead = 8 * 1024 * 1024;
    size_t consecutive{}, stream_bytes{}, ready_hits{}, lead = initial_lead;
    void ResetStream() {
        last = {};
        consecutive = stream_bytes = ready_hits = 0;
        lead = initial_lead;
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
    Range Next(Range current, size_t size, bool ready, bool missed_prefetch) {
        const bool adjacent = last.second && last.first + last.second == current.first;
        if (last.second) {
            auto edge = edges.find(last);
            if (edge != edges.end() && edge->second.next == current)
                edge->second.confirmations = std::min(3u, edge->second.confirmations + 1);
            else if (edge != edges.end())
                edges.erase(edge);
        }
        if (!adjacent || !ready) {
            ready_hits = 0;
            lead = initial_lead;
        } else if (++ready_hits == 4) {
            lead = std::min(lead * 2, max_lead);
            ready_hits = 0;
        }
        consecutive = adjacent ? consecutive + 1 : 1;
        stream_bytes = adjacent ? stream_bytes + current.second : current.second;
        last = current;
        auto edge = edges.find(current);
        if (edge != edges.end() && edge->second.confirmations >= 2)
            return edge->second.next;
        const auto end = current.first + current.second;
        if (missed_prefetch) {
            consecutive = stream_bytes = 0;
            return {};
        }
        if (consecutive < 3 || stream_bytes < 128 * 1024 || end >= size)
            return {};
        return {end, std::min(lead, size-end)};
    }
};
}
