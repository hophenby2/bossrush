/* 仅用于导出器，Steam 纹理与双人版纹理使用相同的滑动窗口。 */
#include <stdint.h>
#ifdef _WIN32
__declspec(dllexport)
#endif
int expand(uint8_t *out, int size, const uint8_t *src, int end, int tokens, int p) {
    int k=0;
    if (p < 12+(tokens+7)/8 || p>end) return -1;
    for(int i=0;i<tokens;i++) {
        if(p>=end || k>=size) return -2;
        if(src[12+i/8] & (128>>(i%8))) {
            if(p+1>=end) return -3;
            int v=(src[p]<<8)+src[p+1], d=v>>5, n=(v&31)+3;
            p+=2;
            if(d==0 || d>k || k+n>size) return -4;
            while(n--) {out[k]=out[k-d];k++;}
        } else out[k++]=src[p++];
    }
    return k;
}
