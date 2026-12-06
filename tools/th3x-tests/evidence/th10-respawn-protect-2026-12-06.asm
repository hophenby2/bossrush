; TH10原作复活/无敌计时证据，2026-12-06。
; SHA-256: 2f14760b6fbbf57549541583283badb9a19a4222b90f0a146d5aa17f01dc9040

; 确认死亡后等待30帧
00425B97: push     ebp
00425B98: call     0x426f70
00425B9D: cmp      dword ptr [ebp + 0x478], 0x1e
00425BA4: jl       0x425d72
00425BAA: mov      eax, dword ptr [0x474c70]
00425BAF: xor      edi, edi
00425BB1: cmp      eax, edi
00425BB3: jge      0x425ca4

; 入场开始设置280
00425CEB: push     0x118
00425CF0: lea      eax, [ebp + 0x430c]
00425CF6: mov      dword ptr [ebp + 0x3cc], edi
00425CFC: mov      dword ptr [ebp + 0x3d0], 0xbb80
00425D06: mov      dword ptr [esi], edi
00425D08: mov      dword ptr [ebp + 0x3c4], 0x43f00000
00425D12: call     0x405410

; 入场60帧转正常状态，不补无敌
00425902: cmp      dword ptr [ebp + 0x478], 0x3c
00425909: jl       0x425d72
0042590F: mov      dword ptr [ebp + 0x458], 1
00425919: mov      eax, dword ptr [ebp + 0x484]
0042591F: xor      ecx, ecx
00425921: test     al, 1
00425923: jne      0x42594e
00425925: or       eax, 1
00425928: mov      dword ptr [ebp + 0x478], ecx
0042592E: mov      dword ptr [ebp + 0x474], 0xfff0bdc1
00425938: mov      dword ptr [ebp + 0x47c], ecx
0042593E: mov      dword ptr [ebp + 0x480], 0x476f78
00425948: mov      dword ptr [ebp + 0x484], eax
0042594E: mov      dword ptr [ebp + 0x478], ecx
00425954: mov      dword ptr [ebp + 0x47c], ecx
0042595A: mov      dword ptr [ebp + 0x474], 0xffffffff

; 同帧继续递减无敌
00425E46: mov      eax, dword ptr [ebp + 0x4310]
00425E4C: xor      edi, edi
00425E4E: cmp      eax, edi
00425E50: jle      0x425ee6
00425E56: mov      ecx, dword ptr [ebp + 0x4318]
00425E5C: mov      edx, eax
00425E5E: mov      dword ptr [ebp + 0x430c], edx
00425E64: fld      dword ptr [ecx]
00425E66: fcomp    dword ptr [0x470b68]
00425E6C: fnstsw   ax
00425E6E: test     ah, 0x41
00425E71: jne      0x425e90
00425E73: fld      dword ptr [ecx]
00425E75: fcomp    dword ptr [0x470b64]
00425E7B: fnstsw   ax
00425E7D: test     ah, 5
00425E80: jp       0x425e90
00425E82: fld      dword ptr [ebp + 0x4314]
00425E88: fsub     dword ptr [0x470afc]
00425E8E: jmp      0x425e9e
00425E90: fld      dword ptr [ecx]
00425E92: fmul     dword ptr [0x470afc]
00425E98: fsubr    dword ptr [ebp + 0x4314]
00425E9E: fstp     dword ptr [ebp + 0x4314]
00425EA4: fld      dword ptr [ebp + 0x4314]
00425EAA: call     0x463b2c
00425EAF: mov      dword ptr [ebp + 0x4310], eax

; 原Timer赋值
00405410: mov      ecx, dword ptr [eax + 0x10]
00405413: test     cl, 1
00405416: push     esi
00405417: mov      esi, dword ptr [esp + 8]
0040541B: jne      0x405438
0040541D: xor      edx, edx
0040541F: or       ecx, 1
00405422: mov      dword ptr [eax + 4], edx
00405425: mov      dword ptr [eax], 0xfff0bdc1
0040542B: mov      dword ptr [eax + 8], edx
0040542E: mov      dword ptr [eax + 0xc], 0x476f78
00405435: mov      dword ptr [eax + 0x10], ecx
00405438: fild     dword ptr [esp + 8]
0040543C: mov      dword ptr [eax + 4], esi
0040543F: dec      esi
00405440: mov      dword ptr [eax], esi
00405442: fstp     dword ptr [eax + 8]
00405445: pop      esi
00405446: ret      4
