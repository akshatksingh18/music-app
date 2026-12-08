"""Writes MusicCore's synthetic WebM/Opus fixture: two seconds of Opus silence shaped like the
page's audio buffer (EBML header, a Segment of unknown size, Info, Tracks with an OpusHead, Cues,
then Clusters). It also uses a BlockGroup and a Xiph-laced block, and repeats one cluster the way
a re-append would, so the parser's other paths are covered. No real audio; run it with
`python -I scripts/make-opus-fixture.py` after changing the shape."""

import struct
import sys
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "MusicCore/Tests/MusicCoreTests/Fixtures/opus-silence.webm"
SILENCE = bytes([0xF8, 0xFF, 0xFE])  # CELT fullband 20 ms frame of silence (960 samples at 48 kHz)
PRE_SKIP = 312


def size(n: int) -> bytes:
    """An EBML size: the shortest length whose all-ones value (meaning "unknown") stays free."""
    for length in range(1, 9):
        if n < (1 << (7 * length)) - 1:
            return _vint(n, length)
    raise ValueError(n)


def _vint(n: int, length: int) -> bytes:
    return ((1 << (7 * length)) | n).to_bytes(length, "big")


def element(element_id: int, payload: bytes) -> bytes:
    id_bytes = element_id.to_bytes((element_id.bit_length() + 7) // 8, "big")
    return id_bytes + size(len(payload)) + payload


def uint(element_id: int, value: int) -> bytes:
    return element(element_id, value.to_bytes(max(1, (value.bit_length() + 7) // 8), "big"))


def simple_block(relative_ms: int, packet: bytes) -> bytes:
    return element(0xA3, _vint(1, 1) + struct.pack(">hB", relative_ms, 0x80) + packet)


def cluster(start_ms: int, packets: int, first_index: int) -> bytes:
    body = uint(0xE7, start_ms)
    index = 0
    while index < packets:
        relative = index * 20
        if first_index + index == 10:
            # A BlockGroup holding a plain Block.
            block = _vint(1, 1) + struct.pack(">hB", relative, 0x00) + SILENCE
            body += element(0xA0, element(0xA1, block))
            index += 1
        elif first_index + index == 20:
            # Three frames in one Xiph-laced SimpleBlock (flags 0x82); sizes of all but the last.
            laced = _vint(1, 1) + struct.pack(">hB", relative, 0x82) + bytes([2, 3, 3]) + SILENCE * 3
            body += element(0xA3, laced)
            index += 3
        else:
            body += simple_block(relative, SILENCE)
            index += 1
    return element(0x1F43B675, body)


def main() -> int:
    ebml = element(0x1A45DFA3, uint(0x4286, 1) + uint(0x42F7, 1) + uint(0x42F2, 4) + uint(0x42F3, 8)
                   + element(0x4282, b"webm") + uint(0x4287, 4) + uint(0x4285, 2))
    info = element(0x1549A966, uint(0x2AD7B1, 1_000_000) + element(0x4489, struct.pack(">d", 2000.0)))
    opus_head = b"OpusHead" + struct.pack("<BBHIhB", 1, 2, PRE_SKIP, 48_000, 0, 0)
    audio = element(0xE1, element(0xB5, struct.pack(">d", 48_000.0)) + uint(0x9F, 2))
    track = element(0xAE, uint(0xD7, 1) + uint(0x73C5, 1) + uint(0x83, 2) + element(0x86, b"A_OPUS")
                    + element(0x63A2, opus_head) + uint(0x56AA, 6_500_000) + uint(0x56BB, 80_000_000) + audio)
    tracks = element(0x1654AE6B, track)
    cues = element(0x1C53BB6B, element(0xBB, uint(0xB3, 0) + element(0xB7, uint(0xF7, 1) + uint(0xF1, 0))))
    first = cluster(0, 50, 0)
    second = cluster(1000, 50, 50)
    segment_header = (0x18538067).to_bytes(4, "big") + bytes([0x01, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF])
    # The second cluster arrives twice, as when the page appends a range again.
    data = ebml + segment_header + info + tracks + cues + first + second + second
    OUT.write_bytes(data)
    print(f"wrote {OUT.name}: {len(data)} bytes, 100 packets, pre-skip {PRE_SKIP}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
