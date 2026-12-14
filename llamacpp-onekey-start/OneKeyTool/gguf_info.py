# -*- coding: utf-8 -*-
"""Minimal, dependency-free GGUF header reader used by build_presets.py.

Public API expected by build_presets.py:
    parse(path)     -> dict of all GGUF metadata key/value pairs (plus __file_size__)
    summarize(info) -> dict with keys: arch (str), is_moe (bool), size_gb (float)

Only the GGUF header is read; tensor data is never loaded, so this is fast even
for multi-gigabyte models.
"""
import os
import struct

# GGUF value type codes -> (struct format, byte size)
_FMT = {
    0: ('<B', 1),   # UINT8
    1: ('<b', 1),   # INT8
    2: ('<H', 2),   # UINT16
    3: ('<h', 2),   # INT16
    4: ('<I', 4),   # UINT32
    5: ('<i', 4),   # INT32
    6: ('<f', 4),   # FLOAT32
    7: ('<?', 1),   # BOOL
    10: ('<Q', 8),  # UINT64
    11: ('<q', 8),  # INT64
    12: ('<d', 8),  # FLOAT64
}

# Architectures whose weights are Mixture-of-Experts.  Anything ending in
# "moe", plus the qwen4 "exp" (expert) family, is MoE; everything else dense.
_MOE_ARCH_HINTS = ('moe', 'exp')


def _u32(f):
    return struct.unpack('<I', f.read(4))[0]


def _u64(f):
    return struct.unpack('<Q', f.read(8))[0]


def _str(f):
    return f.read(_u64(f)).decode('utf-8', 'replace')


def _val(f, vtype):
    if vtype == 8:  # STRING
        return _str(f)
    if vtype == 9:  # ARRAY
        elem_type = _u32(f)
        count = _u64(f)
        return [_val(f, elem_type) for _ in range(count)]
    fmt, size = _FMT[vtype]
    return struct.unpack(fmt, f.read(size))[0]


def parse(path):
    """Read the GGUF header of *path* into a plain dict."""
    info = {}
    with open(path, 'rb') as f:
        if f.read(4) != b'GGUF':
            raise ValueError('not a GGUF file: %s' % path)
        info['gguf.version'] = _u32(f)
        _n_tensors = _u64(f)
        n_kv = _u64(f)
        for _ in range(n_kv):
            key = _str(f)
            info[key] = _val(f, _u32(f))
    info['__file_size__'] = os.path.getsize(path)
    return info


def summarize(info):
    """Derive the small set of fields build_presets.py needs."""
    arch = str(info.get('general.architecture', '') or '')
    lower = arch.lower()

    # Expert count from any of the common metadata spellings.
    expert_count = 0
    for key in ('llama.expert_count', 'expert_count',
                'qwen4.expert_count', 'qwen35moe.expert_count',
                'minicpm5_moe.expert_count'):
        v = info.get(key)
        if isinstance(v, int) and v > 0:
            expert_count = v
            break

    is_moe = expert_count >= 2 or any(h in lower for h in _MOE_ARCH_HINTS)

    size_gb = info.get('__file_size__', 0) / (1024.0 ** 3)
    return {
        'arch': arch,
        'is_moe': is_moe,
        'size_gb': round(size_gb, 2),
    }
