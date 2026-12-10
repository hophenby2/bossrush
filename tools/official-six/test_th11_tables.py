"""EXE常量读取必须留在实际文件区段内，不能把虚拟零填充或相邻数据当成原表。"""
import struct
import unittest
from export_th11_tables import PE,symbol_address


class TableMappingTests(unittest.TestCase):
    def setUp(self):
        b=bytearray(0x240);b[:2]=b'MZ';struct.pack_into('<I',b,0x3c,0x80)
        b[0x80:0x84]=b'PE\0\0';struct.pack_into('<HHIIIHH',b,0x84,0x14c,1,0,0,0,0xe0,0)
        struct.pack_into('<H',b,0x98,0x10b);struct.pack_into('<I',b,0x98+28,0x400000)
        struct.pack_into('<IIII',b,0x178+8,0x1000,0x2000,0x40,0x200)
        b[0x200:0x240]=bytes(range(64));self.data=b

    def test_actual_file_mapping(self):
        self.assertEqual(PE(self.data).read(0x402010,4),b'\x10\x11\x12\x13')

    def test_reject_virtual_tail(self):
        with self.assertRaises(ValueError):PE(self.data).read(0x40203f,2)

    def test_reject_negative_size(self):
        with self.assertRaises(ValueError):PE(self.data).read(0x402020,-1)

    def test_reject_truncated_section(self):
        with self.assertRaises(ValueError):PE(self.data[:-1])

    def test_reject_wrong_architecture(self):
        struct.pack_into('<H',self.data,0x84,0x8664)
        with self.assertRaises(ValueError):PE(self.data)

    def test_require_unique_source_symbol(self):
        one='symbol = "?g_BulletTypes@@3PAURecord@@A", target = 0x004A3EC0'
        self.assertEqual(symbol_address(one+one,'g_BulletTypes'),0x4a3ec0)
        with self.assertRaises(ValueError):symbol_address(one+one.replace('3EC0','3ED0'),'g_BulletTypes')
        with self.assertRaises(ValueError):symbol_address(one,'g_BulletType')


if __name__=='__main__':unittest.main()
