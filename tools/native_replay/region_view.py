"""读取求解器直接导出的分级二维安全区；不在显示端重新预测弹道。"""
import gzip
import hashlib
from pathlib import Path
import struct


def load_regions(path):
    path = Path(path)
    if not path.exists():
        return None
    snapshots = []
    with gzip.open(path, 'rb') as stream:
        while header := stream.read(40):
            assert len(header) == 40, '分级区域头部被截断'
            tick, x0, y0, width, height = struct.unpack('<5d', header)
            width, height = int(width), int(height)
            assert width > 0 and height > 0
            layers = []
            for _ in [15, 60, 120]:
                count, = struct.unpack('<I', stream.read(4))
                assert count % 2 == 0
                raw = stream.read(count * 4)
                assert len(raw) == count * 4, '分级区域内容被截断'
                runs = list(struct.unpack(f'<{count}I', raw))
                previous = 0
                for start, size in zip(runs[::2], runs[1::2]):
                    assert size > 0 and previous <= start < start + size <= width * height
                    previous = start + size
                layers.append(runs)
            for shorter, longer in zip(layers, layers[1:]):
                j=0
                for start,size in zip(longer[::2],longer[1::2]):
                    while j<len(shorter) and shorter[j]+shorter[j+1]<=start:
                        j+=2
                    assert j<len(shorter) and shorter[j]<=start and start+size<=shorter[j]+shorter[j+1], '长时安全区不包含于短时安全区'
            assert not snapshots or tick > snapshots[-1][0]
            snapshots.append([int(tick), x0, y0, width, height, layers])
    return dict(step=1, horizons=[15, 60, 120], snapshots=snapshots,
                sha256=hashlib.sha256(path.read_bytes()).hexdigest())
