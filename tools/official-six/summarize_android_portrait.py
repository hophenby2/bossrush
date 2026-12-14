#!/usr/bin/env python3
"""核对六作两种自机的竖屏单关、实际战斗画面和触屏按钮。"""
import argparse
import json
from pathlib import Path
from android_native import digest, image_error
from android_matrix import validate
from summarize_android import GAMES


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('runs', type=Path, nargs='+')
    p.add_argument('--output', type=Path, required=True)
    a = p.parse_args(); rows = []; keys = set(); apks = set(); sources = set()
    for folder in a.runs:
        frozen = json.loads((folder / 'frozen.json').read_text())
        receipt = json.loads((folder / 'result.json').read_text())
        q, report = receipt['request'], receipt['report']
        game = q['works'][0]['game']; project = q.get('machine') == 'project:reimu_player'
        assert (game, project) not in keys and game in GAMES
        keys.add((game, project)); apks.add(frozen['apk_sha256']); sources.add(frozen['source_fingerprint'])
        validate(folder, {frozen['apk_sha256']})
        assert digest(Path(frozen['apk'])) == frozen['apk_sha256']
        assert q['portrait'] and q['case_id'] and q['modes'] == ['timeout']
        assert report['window']['portrait'] and report['window']['platform'] == 'Android'
        assert report['window']['ffi_os'] == 'Linux' and report['window']['ffi_arch'] == 'arm64'
        assert len(report['records']) == 1 and report['records'][0]['remaining'] == 0
        views = json.loads((folder / 'capture-views.json').read_text()); captures = []
        for path in sorted((folder / 'snapshot').glob('*.png')):
            view = views['snapshot/' + path.name]
            assert view['portrait'] and view['input_rendered'] and view['end_scene_canonical']
            assert not view['input_loading'] and not view['input_menu'] and not image_error(path.read_bytes(), view)
            captures.append(dict(name=path.name, sha256=digest(path), view=view))
        assert captures
        rows.append(dict(game=game, project=project, path=str(folder.resolve()),
                         result_sha256=digest(folder / 'result.json'), captures=captures, receipt=receipt))
    assert keys == {(game, project) for game in GAMES for project in (False, True)}
    assert len(apks) == len(sources) == 1
    result = dict(passed=True, scope='六作原作默认自机及项目灵梦的竖屏指定单关退出、清场及实际安卓系统战斗截图；12项定向回归，原作自机另含实际拖动；不代表竖屏全量或性能验收。',
                  apk_sha256=next(iter(apks)), source_fingerprint=next(iter(sources)), flows=12, runs=rows)
    a.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    print('六作竖屏单关通过', len(rows))


if __name__ == '__main__':
    main()
