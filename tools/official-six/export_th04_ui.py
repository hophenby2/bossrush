#!/usr/bin/env python3
"""从固定TH04上游导出结算SJIS/外字文本，保留原始字节。"""
import argparse,hashlib,json,re,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args()
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    src=args.repo/'port64/bonus_text.hpp';entries=[]
    for name,wire in re.findall(r'inline const std::string (\w+)="([^"]*)";',src.read_text()):
        assert re.fullmatch(r'(?:\\x[0-9a-f]{2})+',wire);data=bytes.fromhex(wire.replace('\\x',''))
        entries.append((name,data))
    assert len(entries)==28,len(entries)
    out=ROOT/'mod/GAME/original/4/bonus_text.lua'
    out.write_text('-- 由export_th04_ui.py从固定上游bonus_text.hpp生成；N0zoM1z0 MIT，SJIS原字节。\nreturn{\n'+''.join('    '+name+'="'+''.join('\\%03d'%b for b in data)+'",\n'for name,data in entries)+'}\n')
    report=dict(upstream_commit=head,source_sha256=hashlib.sha256(src.read_bytes()).hexdigest(),output_sha256=hashlib.sha256(out.read_bytes()).hexdigest(),entries=len(entries))
    (ROOT/'tools/official-six/th04-ui-manifest.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04结算文本导出',len(entries),'项')
if __name__=='__main__':main()
