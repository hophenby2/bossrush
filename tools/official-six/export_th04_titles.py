#!/usr/bin/env python3
"""导出固定上游经过原始MAIN核验的Shift-JIS关卡和BGM标题。"""
import argparse,ast,hashlib,json,re,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    source=a.repo/'port64/hud_titles.cpp';tables={}
    for name in('stage_names','bgm_names'):
        block=re.search(r'constexpr std::string_view '+name+r'\[\]\{(.*?)\};',source.read_text(),re.S).group(1)
        tables[name]=[ast.literal_eval('b'+x).hex()for x in re.findall(r'"(?:[^"\\]|\\.)*"',block)]
    assert len(tables['stage_names'])==8 and len(tables['bgm_names'])==17
    output=ROOT/'mod/GAME/original/4/title_text.lua'
    output.write_text('-- 来源：固定上游hud_titles.cpp中经过原始MAIN核对的Shift-JIS标题。\nreturn {stage_names={'+','.join('"'+v+'"'for v in tables['stage_names'])+'},bgm_names={'+','.join('"'+v+'"'for v in tables['bgm_names'])+'}}\n')
    report=dict(upstream_commit=head,source=str(source),source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),output=str(output.relative_to(ROOT)),output_sha256=hashlib.sha256(output.read_bytes()).hexdigest(),exporter_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest())
    (ROOT/'tools/official-six/th04-title-text-manifest.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
if __name__=='__main__':main()
