"""读入构建管线生成的图集矩形；Windows不把整页伪装成原散图。"""
import json
import re


def read_atlases(path):
    frames={}
    pattern=r'\s*\[("(?:\\.|[^"\\])*")\]=\{("(?:\\.|[^"\\])*"),(\d+),(\d+),(\d+),(\d+)\},\s*'
    for line in path.read_text(encoding='utf-8').splitlines():
        if line.strip() in {'return {','}'}:continue
        row=re.fullmatch(pattern,line)
        assert row,f'图集清单格式变化：{path}/{line}'
        frames[json.loads(row[1])]=[json.loads(row[2]),*map(int,row.groups()[2:])]
    return frames
