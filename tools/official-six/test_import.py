"""磁盘导入的格式边界；验证分片文件和损坏链，避免提取出错误的原作资料。"""
import struct
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from import_sources import Fat12,import_windows,WINDOWS_EXE


def image():
    sector, partition, sectors = 512, 1024, 128
    raw = bytearray(partition + sector * sectors)
    struct.pack_into('<8I', raw, 0, 0, 20, 512, len(raw) - 512, 512, 8, 2, 8)
    struct.pack_into('<HBHBHHBH', raw, partition + 11, sector, 1, 1, 2, 16, sectors, 0xf8, 1)
    fat = bytearray(sector)
    fat[:3] = b'\xfe\xff\xff'  # 与本地 PC-98 DOS 镜像相同的保留项。
    def link(c, following):
        at = c + c // 2
        word = int.from_bytes(fat[at:at + 2], 'little')
        word = ((word & 15) | following << 4) if c & 1 else ((word & 0xf000) | following)
        fat[at:at + 2] = word.to_bytes(2, 'little')
    link(2, 0xfff); link(3, 5); link(5, 0xfff)
    raw[1536:2048] = raw[2048:2560] = fat
    def entry(at, name, attr, first, size):
        raw[at:at + 11] = name
        raw[at + 11] = attr
        struct.pack_into('<HI', raw, at + 26, first, size)
    entry(2560, b'GENSO      ', 16, 2, 0)
    entry(3072, b'MAIN    EXE', 32, 3, 700)
    raw[3584:4096] = b'A' * 512
    raw[4608:4796] = b'B' * 188
    return raw


class ImportTests(unittest.TestCase):
    def test_fragmented_file(self):
        fat = Fat12(image())
        self.assertEqual(fat.read('GENSO/MAIN.EXE'), b'A' * 512 + b'B' * 188)

    def test_mirror_disagreement(self):
        raw = image(); raw[2048 + 9] ^= 1
        with self.assertRaises(ValueError): Fat12(raw)

    def test_cycle(self):
        fat = Fat12(image())
        table = bytearray(fat.fat)
        table[4] = (table[4] & 15) | 3 << 4
        table[5] = 0
        fat.fat = table
        with self.assertRaises(ValueError): fat.read('GENSO/MAIN.EXE')

    def test_truncated_image(self):
        with self.assertRaises(ValueError): Fat12(image()[:-1])

    def test_no_parent_paths(self):
        with self.assertRaises(ValueError): Fat12(image()).read('GENSO/../MAIN.EXE')

    def test_duplicate_dat_scripts_are_rejected_before_extraction(self):
        with tempfile.TemporaryDirectory()as raw:
            root=Path(raw);(root/'th12.dat').touch()
            size,sha256=WINDOWS_EXE[12]
            listing=b'Name Size Stored\nstage01.ecl 32 16\nstage01.ecl 48 24\n'
            with patch('import_sources.identity',return_value={'size':size,'sha256':sha256}),patch('import_sources.run',return_value=listing)as run:
                with self.assertRaisesRegex(ValueError,'重复资料条目'):import_windows(12,root,root,root/'output')
                self.assertEqual(run.call_count,1)


if __name__ == '__main__':
    unittest.main()
