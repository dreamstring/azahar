// Copyright 2018-2026 Citra Emulator Project / Azahar Emulator Project
// Licensed under GPLv2 or any later version
// Refer to the misc/licenses/gplv2.txt file included.

#include "core/file_sys/artic_probe.h"
#include <algorithm>
#include <fstream>
#include "core/file_sys/layered_fs.h"
#include <vector>
#include <cryptopp/aes.h>
#include <cryptopp/modes.h>
#include "common/archives.h"
#include "common/logging/log.h"
#include "core/file_sys/archive_artic.h"
#include "core/file_sys/archive_backend.h"
#include "core/file_sys/romfs_reader.h"
#include "core/hle/service/fs/fs_user.h"
#include "core/loader/loader.h"

SERIALIZE_EXPORT_IMPL(FileSys::DirectRomFSReader)

namespace FileSys {

std::size_t DirectRomFSReader::ReadFile(std::size_t offset, std::size_t length, u8* buffer) {
    length = std::min(length, GetSize() - offset);
    if (length == 0)
        return 0; // Crypto++ does not like zero size buffer

    const auto segments = BreakupRead(offset, length);
    std::size_t read_progress = 0;

    // Skip cache if the read is too big
    if (segments.size() == 1 && segments[0].second > cache_line_size) {
        length = file->ReadAtBytes(buffer, length, offset);
        LOG_TRACE(Service_FS, "RomFS Cache SKIP: offset={}, length={}", offset, length);
        return length;
    }

    // TODO(PabloMK7): Make cache thread safe, read the comment in CacheReady function.
    // std::unique_lock<std::shared_mutex> read_guard(cache_mutex);
    for (const auto& seg : segments) {
        std::size_t read_size = cache_line_size;
        std::size_t page = OffsetToPage(seg.first);
        // Check if segment is in cache
        auto cache_entry = cache.request(page);
        if (!cache_entry.first) {
            // If not found, read from disk and cache the data
            read_size = file->ReadAtBytes(cache_entry.second.data(), read_size, page);
            LOG_TRACE(Service_FS, "RomFS Cache MISS: page={}, length={}, into={}", page, seg.second,
                      (seg.first - page));
        } else {
            LOG_TRACE(Service_FS, "RomFS Cache HIT: page={}, length={}, into={}", page, seg.second,
                      (seg.first - page));
        }
        std::size_t copy_amount =
            (read_size > (seg.first - page))
                ? std::min((seg.first - page) + seg.second, read_size) - (seg.first - page)
                : 0;
        std::memcpy(buffer + read_progress, cache_entry.second.data() + (seg.first - page),
                    copy_amount);
        read_progress += copy_amount;
    }
    return read_progress;
}

bool DirectRomFSReader::AllowsCachedReads() const {
    return true;
}

bool DirectRomFSReader::CacheReady(std::size_t file_offset, std::size_t length) {
    auto segments = BreakupRead(file_offset, length);
    if (segments.size() == 1 && segments[0].second > cache_line_size) {
        return false;
    } else {
        // TODO(PabloMK7): Since the LRU cache is not thread safe, a lock must be used.
        // However, this completely breaks the point of using a cache, because
        // smaller reads may be blocked by bigger reads. For now, always return
        // data being in cache to prevent the need of a lock, and only read data
        // asynchronously if it is too big to use the cache.
        /*
        std::shared_lock<std::shared_mutex> read_guard(cache_mutex);
        for (auto it = segments.begin(); it != segments.end(); it++) {
            if (!cache.contains(OffsetToPage(it->first)))
                return false;
        }
        */
        return true;
    }
}

std::vector<std::pair<std::size_t, std::size_t>> DirectRomFSReader::BreakupRead(
    std::size_t offset, std::size_t length) {

    std::vector<std::pair<std::size_t, std::size_t>> ret;

    // Reads bigger than the cache line size will probably never hit again
    if (length > cache_line_size) {
        ret.push_back(std::make_pair(offset, length));
        return ret;
    }

    std::size_t curr_offset = offset;
    while (length) {
        std::size_t next_page = OffsetToPage(curr_offset + cache_line_size);
        std::size_t curr_page_len = std::min(length, next_page - curr_offset);
        ret.push_back(std::make_pair(curr_offset, curr_page_len));
        curr_offset = next_page;
        length -= curr_page_len;
    }
    return ret;
}

ArticRomFSReader::ArticRomFSReader(std::shared_ptr<Network::ArticBase::Client>& cli,
                                   bool is_update_romfs, u64 title_id)
    : client(cli), cache(cli) {
    auto req = client->NewRequest("FSUSER_OpenFileDirectly");

    FileSys::Path archive(FileSys::LowPathType::Empty, {});
    std::vector<u8> fileVec(0xC);
    fileVec[0] = static_cast<u8>(is_update_romfs ? 5 : 0);
    FileSys::Path file(FileSys::LowPathType::Binary, fileVec);

    req.AddParameterS32(static_cast<s32>(Service::FS::ArchiveIdCode::SelfNCCH));

    auto archive_buf = ArticArchive::BuildFSPath(archive);
    req.AddParameterBuffer(archive_buf.data(), archive_buf.size());
    auto file_buf = ArticArchive::BuildFSPath(file);
    req.AddParameterBuffer(file_buf.data(), file_buf.size());

    req.AddParameterS32(1);
    req.AddParameterS32(0);

    auto resp = client->Send(req);

    if (!resp.has_value() || !resp->Succeeded()) {
        load_status = Loader::ResultStatus::Error;
        return;
    }
    if (resp->GetMethodResult() != 0) {
        load_status = Loader::ResultStatus::ErrorNotUsed;
        return;
    }

    auto handle_buf = resp->GetResponseBuffer(0);
    if (!handle_buf.has_value() || handle_buf->second != sizeof(s32)) {
        load_status = Loader::ResultStatus::Error;
        return;
    }

    romfs_handle = *reinterpret_cast<s32*>(handle_buf->first);

    req = client->NewRequest("FSFILE_GetSize");

    req.AddParameterS32(romfs_handle);

    resp = client->Send(req);

    if (!resp.has_value() || !resp->Succeeded()) {
        load_status = Loader::ResultStatus::Error;
        return;
    }
    if (resp->GetMethodResult() != 0) {
        load_status = Loader::ResultStatus::ErrorNotUsed;
        return;
    }

    auto size_buf = resp->GetResponseBuffer(0);
    if (!size_buf.has_value() || size_buf->second != sizeof(u64)) {
        load_status = Loader::ResultStatus::Error;
        return;
    }

    data_size = static_cast<size_t>(*reinterpret_cast<u64*>(size_buf->first));
    if (ArticProbe::prefetch) plan.Load(title_id, is_update_romfs, data_size);
    ArticProbe::Record(is_update_romfs ? "update" : "base", romfs_handle, 0, data_size);
    if (ArticProbe::prefetch)
        LoadWarmRanges(title_id, is_update_romfs);
    if (is_update_romfs && ArticProbe::Enabled()) {
        if (const char* path = std::getenv("AZAHAR_ARTIC_METADATA")) {
            RomFSHeader header{};
            auto res = cache.ReadFromArtic(romfs_handle, reinterpret_cast<u8*>(&header), sizeof(header), 0);
            const size_t count = header.file_data_offset;
            if (!res.Failed() && res.Unwrap() == sizeof(header) && header.header_length == sizeof(header) &&
                count >= sizeof(header) && count <= std::min<size_t>(data_size, 4 * 1024 * 1024)) {
                std::vector<u8> metadata(count);
                res = cache.ReadFromArtic(romfs_handle, metadata.data(), count, 0);
                if (!res.Failed() && res.Unwrap() == count)
                    std::ofstream(path, std::ios::binary).write(reinterpret_cast<const char*>(metadata.data()), count);
            }
        }
    }
    load_status = Loader::ResultStatus::Success;
}

const u8* ArticRomFSReader::FindWarmRange(size_t offset, size_t length) const {
    auto it = warm_ranges.upper_bound(offset);
    if (it == warm_ranges.begin())
        return nullptr;
    --it;
    const size_t delta = offset - it->first;
    const auto& bytes = it->second;
    return delta < bytes.size() && length <= bytes.size() - delta ? bytes.data() + delta : nullptr;
}

void ArticRomFSReader::LoadWarmRanges(u64 title, bool update) {
    const char* path = std::getenv("AZAHAR_ARTIC_WARM_PROFILE");
    if (!title)
        return;
    std::ifstream in(path ? std::string(path) : FileUtil::GetUserPath(FileUtil::UserPath::CacheDir) + "artic-warm-profile.txt");
    size_t remaining = 4 * 1024 * 1024;
    u64 id, size, offset, length;
    unsigned role;
    while (in >> id >> role >> size >> offset >> length) {
        // Roles 2 and 3 describe completed sequential runs in base and update RomFS.
        if (role == unsigned(update) + 2 && id == title && size == data_size &&
            offset < size && length >= 8 * 1024 * 1024 && length <= size - offset &&
            learned_stream_ends.size() < 64) {
            learned_stream_ends[offset] = offset + length;
            continue;
        }
        if (id != title || role != unsigned(update) || size != data_size || !length ||
            offset >= size || length > size - offset || length > remaining ||
            length > 1024 * 1024 || warm_ranges.contains(offset))
            continue;
        remaining -= length;
        std::vector<u8> bytes(length);
        auto reply = cache.ReadFromArtic(romfs_handle, bytes.data(), length, offset);
        if (reply.Failed() || reply.Unwrap() != length)
            break;
        warm_ranges.emplace(offset, std::move(bytes));
        ArticProbe::Record("warm_fill", romfs_handle, offset, length);
    }
}

ArticRomFSReader::~ArticRomFSReader() {
    CloseFile();
}

// One bounded request at a time. Only publish a complete reply from the current stream.
void ArticRomFSReader::FillWindow() {
    const size_t capacity = window.size();
    std::vector<u8> block(ArticReadPlan::max_chunk);
    std::unique_lock lock(stream_mutex);
    while (true) {
        stream_cv.wait(lock, [&] {
            return closing || (pending_reads.load() == 0 && active && end < target_end &&
                               end - begin < capacity);
        });
        if (closing)
            return;
        const auto offset = end;
        const auto epoch = generation;
        const auto chunk = std::min(plan.ChunkSize(), client->GetServerRequestMaxSize() - size_t{0x100});
        const auto count = std::min({chunk, target_end - end, capacity - (end - begin)});
        lock.unlock();
        const auto started = ArticProbe::Clock::now();
        auto reply = cache.ReadFromArtic(romfs_handle, block.data(), count, offset);
        lock.lock();
        if (ArticProbe::Enabled() && !reply.Failed())
            ArticProbe::Record("prefetch", romfs_handle, offset, reply.Unwrap(),
                               ArticProbe::Elapsed(started));
        if (generation != epoch) {
            if (!reply.Failed())
                ArticProbe::Record("prefetch_discarded", romfs_handle, offset, reply.Unwrap());
            stream_cv.notify_all();
            continue;
        }
        if (reply.Failed() || reply.Unwrap() != count) {
            active = false;
            stream_cv.notify_all();
            continue;
        }
        const size_t position = offset % capacity;
        const size_t head = std::min(count, capacity - position);
        std::copy_n(block.data(), head, window.data() + position);
        std::copy_n(block.data() + head, count - head, window.data());
        end += count;
        stream_cv.notify_all();
        if (end - begin == capacity)
            LOG_INFO(Service_FS, "Artic read-ahead window full at offset {}", end);
    }
}

void ArticRomFSReader::RetainRead(ReadRange range, const u8* buffer) {
    while (retained_bytes + range.second > retention_budget || retained_reads.size() >= 8192) {
        const auto oldest = retained_order.back();
        retained_bytes -= oldest.second;
        retained_reads.erase(oldest);
        retained_order.pop_back();
    }
    std::vector<u8> data(buffer, buffer + range.second);
    retained_order.push_front(range);
    try {
        retained_reads.emplace(range, RetainedRead{std::move(data), retained_order.begin()});
    } catch (...) {
        retained_order.pop_front();
        throw;
    }
    retained_bytes += range.second;
}

std::size_t ArticRomFSReader::ReadFile(std::size_t offset, std::size_t length, u8* buffer) {
    const auto start = ArticProbe::Enabled() ? ArticProbe::Clock::now() : ArticProbe::Clock::time_point{};
    if (offset >= data_size || !length)
        return 0;
    length = std::min(length, data_size - offset);
    ++pending_reads;
    std::unique_lock lock(stream_mutex);
    --pending_reads;
    stream_cv.notify_all();
    if (closing)
        return 0;
    if (const auto* bytes = FindWarmRange(offset, length)) {
        std::copy_n(bytes, length, buffer);
        ArticProbe::Record("warm_hit", romfs_handle, offset, length, ArticProbe::Elapsed(start));
        return length;
    }
    const ReadRange range{offset, length};
    auto retained = retained_reads.find(range);
    const bool revisit = retained != retained_reads.end();
    const auto demand_end = offset + length;
    const auto ready = [&] {
        return active && offset >= begin && offset <= end && demand_end <= end;
    };
    bool joined = false;
    bool timed_out = false;
    if (!revisit && !ready() && active && offset == begin && demand_end <= target_end &&
        length <= window.size()) {
        const size_t epoch = generation;
        // Share the worker's sequential read when it covers this demand. A
        // seek bypasses the worker, and a stalled link cannot hold the caller
        // indefinitely. The budget accounts for the transfer size.
        const auto budget = std::chrono::milliseconds(std::clamp<size_t>(length / 256, 45, 900));
        timed_out = !stream_cv.wait_for(lock, budget, [&] {
            return closing || !active || generation != epoch || ready();
        });
        if (closing)
            return 0;
        joined = generation == epoch && ready();
        // Another foreground read may have updated the retention map.
        retained = retained_reads.find(range);
        if (timed_out)
            ArticProbe::Record("prefetch_timeout", romfs_handle, offset, length);
    }
    const bool usable_revisit = retained != retained_reads.end();
    const bool hit = !usable_revisit && ready();
    const bool missed_prefetch = !usable_revisit && active && offset == begin && demand_end > end;
    if (missed_prefetch)
        ArticProbe::Record("prefetch_late", romfs_handle, offset, demand_end - end);
    const auto capacity = window.size();
    const size_t partial = missed_prefetch ? end - begin : 0;
    const auto copy_from_window = [&](size_t count) {
        const auto head = std::min(count, capacity - offset % capacity);
        std::copy_n(window.data() + offset % capacity, head, buffer);
        std::copy_n(window.data(), count - head, buffer + head);
    };
    size_t received = length;
    if (usable_revisit) {
        retained_order.splice(retained_order.begin(), retained_order, retained->second.position);
        std::copy_n(retained->second.data.data(), length, buffer);
    } else if (hit) {
        copy_from_window(length);
        // Only promote bytes the game requested. Cap individual entries so a large
        // streamed read cannot evict the entire revisit cache in one operation.
        if (length <= 512 * 1024)
            RetainRead(range, buffer);
    } else {
        if (partial) {
            copy_from_window(partial);
            ArticProbe::Record("prefetch_partial", romfs_handle, offset, partial);
        } else if (active && end > begin) {
            ArticProbe::Record("prefetch_discarded", romfs_handle, begin, end - begin);
        }
        ++generation;
        active = false;
        stream_cv.notify_all();
        auto res = partial ? cache.ReadFromArtic(romfs_handle, buffer + partial, length - partial,
                                                 offset + partial)
                           : cache.Read(romfs_handle, offset, length, buffer);
        if (res.Failed()) {
            plan.ResetStream();
            ArticProbe::Record("error", romfs_handle, offset, 0);
            return 0;
        }
        received = partial + res.Unwrap();
        if (partial && received == length && length <= 512 * 1024)
            RetainRead(range, buffer);
    }
    ArticReadPlan::Range next{};
    if (ArticProbe::prefetch && received == length)
        next = plan.Next({offset, received}, data_size, hit && !joined, missed_prefetch, hit && joined, timed_out);
    else
        plan.ResetStream();
    // A learned jump often repeats a read already held by the ordinary cache.
    if (next.second && (retained_reads.contains(next) ||
                        (next.first != offset + received && cache.HasPayload(next.first, next.second))))
        next = {};
    if (!next.second) {
        const size_t remaining = hit ? offset + received : begin;
        if (active && end > remaining)
            ArticProbe::Record("prefetch_discarded", romfs_handle, remaining, end - remaining);
        ++generation;
        active = false;
    } else {
        if ((!hit && !usable_revisit) || !active || next.first < begin || next.first > end ||
            next.first != offset + received) {
            const size_t remaining = hit ? offset + received : begin;
            if (active && end > remaining)
                ArticProbe::Record("prefetch_discarded", romfs_handle, remaining, end - remaining);
            ++generation;
            begin = end = next.first;
        } else {
            begin = next.first;
        }
        active = true;
        target_end = next.first + next.second;
        if (next.first == offset + received) {
            auto boundary = learned_stream_ends.upper_bound(offset);
            if (boundary != learned_stream_ends.begin()) {
                const auto limit = std::prev(boundary)->second;
                if (next.first <= limit)
                    target_end = std::min(target_end, limit);
            }
        }
        if (!worker.joinable()) {
            try {
                window.resize(std::min(data_size, window_size));
            } catch (const std::bad_alloc&) {
                active = false;
                ArticProbe::Record(usable_revisit ? "retained_hit" : hit ? (joined ? "joined" : "hit") : "fallback",
                                   romfs_handle, offset, received, ArticProbe::Elapsed(start));
                return received;
            }
            LOG_INFO(Service_FS, "Artic read-ahead capacity: {} bytes", window.size());
            worker = std::thread(&ArticRomFSReader::FillWindow, this);
        }
        stream_cv.notify_all();
    }
    stream_cv.notify_all();
    if (ArticProbe::Enabled())
        ArticProbe::Record(usable_revisit ? "retained_hit" : hit ? (joined ? "joined" : "hit") : "fallback", romfs_handle, offset, received, ArticProbe::Elapsed(start));
    return received;
}
bool ArticRomFSReader::AllowsCachedReads() const {
    return true;
}

bool ArticRomFSReader::CacheReady(std::size_t file_offset, std::size_t length) {
    {
        std::lock_guard lock(stream_mutex);
        if (FindWarmRange(file_offset, length) || retained_reads.contains({file_offset, length}))
            return true;
        if (active && file_offset >= begin && file_offset <= end && length <= end - file_offset)
            return true;
    }
    return cache.CacheReady(file_offset, length);
}

void ArticRomFSReader::CloseFile() {
    {
        std::lock_guard lock(stream_mutex);
        if (closing)
            return;
        closing = true;
        stream_cv.notify_all();
    }
    if (worker.joinable())
        worker.join();
    if (romfs_handle != -1) {
        auto req = client->NewRequest("FSFILE_Close");
        req.AddParameterS32(romfs_handle);
        client->Send(req);
        romfs_handle = -1;
    }
}

} // namespace FileSys
