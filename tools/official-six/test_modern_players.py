"""验证SHT边界、三作不同偏移口径及原始弧度保留。"""
import struct,unittest
from export_modern_players import parse


class ModernPlayerTests(unittest.TestCase):
    def make(self,game):
        modern=game==16;count=10 if modern else 1;table=0x190 if modern else 0x268
        header=table+count*(4 if modern else 8);stride=0x58 if modern else 0x34
        raw=bytearray(header+stride+4)
        struct.pack_into('<HH',raw,0,4 if modern else 3,count)
        struct.pack_into('<4fii',raw,0x10,4.5,2,3.125,1.25,4,100)
        for i in range(count):
            if modern:struct.pack_into('<I',raw,table+i*4,0)
            else:struct.pack_into('<Ii',raw,table+i*8,header,999)
        struct.pack_into('<bbh6f',raw,header,3,1,15,-10,-8,18,48,-1.5,24)
        if modern:struct.pack_into('<BBhhbb4I',raw,header+0x20,1,2,0x0705,6,30,2,1,2,0,3)
        else:struct.pack_into('<bBhhh4I',raw,header+0x1c,1,2,5,7,6,1,2,0,3)
        raw[header+stride]=255
        return raw,header,stride

    def test_pointer_bases_and_raw_angle(self):
        for game in (11,12,16):
            raw,offset,_=self.make(game);data=parse(raw,game);shot=data['groups'][0]['shots'][0]
            self.assertEqual(data['groups'][0]['offset'],offset)
            self.assertEqual(shot['angle'],-1.5)
            self.assertEqual(shot['callbacks'],[1,2,0,3])
            self.assertEqual(shot['hitbox'],[18,48])
            self.assertEqual(data['speed'],[4.5,2,3.125,1.25])
            self.assertEqual(len(data['groups']),10 if game==16 else 1)

    def test_long_timer_is_separate(self):
        raw,_,_=self.make(16);shot=parse(raw,16)['groups'][0]['shots'][0]
        self.assertEqual((shot['interval'],shot['phase'],shot['long_period'],shot['long_phase']),(3,1,30,2))
        self.assertEqual(shot['animation'],0x0705)

    def test_absolute_pointer_cannot_enter_header(self):
        raw,_,_=self.make(11);struct.pack_into('<I',raw,0x268,12)
        with self.assertRaises(ValueError):parse(raw,11)

    def test_relative_pointer_cannot_leave_file(self):
        raw,_,_=self.make(16);struct.pack_into('<I',raw,0x190,0xffffff00)
        with self.assertRaises(ValueError):parse(raw,16)

    def test_missing_terminator(self):
        raw,_,_=self.make(12)
        with self.assertRaises(ValueError):parse(raw[:-4],12)

    def test_zero_period(self):
        raw,offset,_=self.make(11);raw[offset]=0
        with self.assertRaises(ValueError):parse(raw,11)


if __name__=='__main__':unittest.main()
