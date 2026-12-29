"""Convert floating-point game effects to the PCM format used on all hosts."""
import io
import struct
import sys
import wave
from array import array


def normalize_wav(data):
    # fire00.wav 是 IEEE float，桌面和移动端共用的资源处理器只接受 PCM。
    offset=data.index(b'fmt ')+8
    kind,channels,rate,_,_,bits=struct.unpack_from('<HHIIHH',data,offset)
    if kind!=3:return data
    if bits!=32:raise ValueError('不支持的浮点音频格式')
    chunk=data.index(b'data',offset+16)
    count=struct.unpack_from('<I',data,chunk+4)[0]
    samples=struct.iter_unpack('<f',data[chunk+8:chunk+8+count])
    pcm=array('h',(min(32767,max(-32768,round(x*32768))) for x, in samples))
    if sys.byteorder!='little':pcm.byteswap()
    out=io.BytesIO()
    with wave.open(out,'wb') as f:
        f.setparams((channels,2,rate,0,'NONE','NONE'))
        f.writeframes(pcm.tobytes())
    return out.getvalue()
