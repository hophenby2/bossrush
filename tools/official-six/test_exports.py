"""验证文本/二进制边界，避免导出时丢失原始数据语义。"""
import subprocess
import unittest
from export_ecl import arguments
from export_pc98 import bfnt, th04_std
from lua_data import lua


class ExportTests(unittest.TestCase):
    def test_lua_control_bytes(self):
        value='日文,\x00\x012\\u0000\r\n"'
        result=subprocess.check_output(['luajit','-e','io.write('+lua(value)+')'])
        self.assertEqual(result,value.encode())

    def test_ecl_arguments(self):
        a=arguments('"a,b", _Sf [0], [4.0f], #ffffffff, Main_12')
        self.assertEqual(a,[{'value':'a,b','type':'s'}, {'var':0,'type':'i','cast':'Sf'},
                            {'var':4.0,'type':'f'}, {'value':-1,'type':'i','bits':4294967295}, {'label':'Main_12'}])

    def test_font_remains_original(self):
        original=b'BFNT\x1a\0'+bytes(26)
        exported=bfnt(original)
        self.assertEqual(bytes.fromhex(exported['bytes']),original)
        self.assertNotIn('pixels',exported)

    def test_std_rejects_truncation(self):
        with self.assertRaises(ValueError): th04_std(bytes((40,0,0,0,1,1,0)))


if __name__ == '__main__': unittest.main()
