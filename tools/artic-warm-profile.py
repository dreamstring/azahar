"""Train a bounded Artic warm-up profile for an immutable RomFS from a demand trace."""
import argparse
import csv
from collections import defaultdict
from pathlib import Path

MAX_RANGE = 1024 * 1024
MAX_GAP = 256 * 1024
ROMFS_BUDGET = 4 * MAX_RANGE

def dense_ranges(requests):
    groups = []
    for start, end in sorted(set(requests)):
        if (not groups or start > groups[-1][-1][1] + MAX_GAP
                or end - groups[-1][0][0] > MAX_RANGE):
            groups.append([])
        groups[-1].append((start, end))
    for group in groups:
        start = group[0][0]
        end = max(b for _, b in group)
        covered = 0
        previous_end = start
        for a, b in group:
            covered += max(0, b - max(a, previous_end))
            previous_end = max(previous_end, b)
        if len(group) >= 6 and covered * 4 >= end - start:
            yield len(group) / (end - start), start, end - start

def train(trace, title):
    roles = {}
    reads = defaultdict(list)
    streams = {}
    limits = defaultdict(set)

    def finish(role):
        if role in streams:
            start, end, count = streams.pop(role)
            if count >= 16 and end - start >= 8 * 1024 * 1024:
                limits[role].add((start, end - start))
    with trace.open() as source:
        for _, event, handle, offset, size, elapsed in csv.reader(source):
            offset, size, elapsed = map(int, (offset, size, elapsed))
            if event in ('base', 'update'):
                roles[handle] = (int(event == 'update'), size)
            if event in ('hit', 'joined', 'fallback', 'warm_hit') and handle in roles:
                role = roles[handle]
                if role in streams and streams[role][1] != offset:
                    finish(role)
                start, _, count = streams.get(role, (offset, offset, 0))
                streams[role] = (start, offset + size, count + 1)
            if event == 'fallback' and handle in roles and 0 < size <= 16384 and elapsed >= 5000:
                reads[roles[handle]].append((offset, offset + size))
    lines = []
    for (role, romfs_size), requests in reads.items():
        remaining = ROMFS_BUDGET
        for _, start, length in sorted(dense_ranges(requests), reverse=True):
            if length <= remaining:
                lines.append(f'{title} {role} {romfs_size} {start} {length}\n')
                remaining -= length
    # Only keep runs with an observed subsequent non-contiguous demand.
    for (role, romfs_size), ranges in limits.items():
        for start, size in sorted(ranges, key=lambda r: -r[1])[:64]:
            lines.append(f'{title} {role + 2} {romfs_size} {start} {size}\n')
    return ''.join(lines)

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('trace', type=Path)
    parser.add_argument('title', type=lambda value: int(value, 16))
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    args.output.write_text(train(args.trace, args.title), encoding='ascii')
