#!/usr/bin/env python3
"""实际Metal比较项目原64像素大玉与PC98词条合成，含黑白轮廓和自机层透过。"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import uuid

from PIL import Image, ImageChops
from native import ROOT, fingerprints, render_errors
from runtime_th12_batch import clone
from summarize_th12_practice import bundled


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--app', type=Path, default=ROOT / 'macos/dist/Boss Rush HD.app')
    args = parser.parse_args()
    out = args.out.resolve()
    assert not out.exists()
    signature, code = fingerprints(args.app)
    out.mkdir(parents=True)
    app, data = out / 'Boss Rush HD.app', out / 'data'
    shutil.copytree(args.app, app, copy_function=clone, symlinks=True)
    data.mkdir()
    binary = app / 'Contents/MacOS/BossRushHD'
    frozen = dict(code=code, binary=hashlib.sha256(binary.read_bytes()).hexdigest())
    request = dict(run_id=uuid.uuid4().hex, source_fingerprint=signature)
    config = out / 'request.json'
    config.write_text(json.dumps(request, indent=2) + '\n')
    env = dict(os.environ, BOSSRUSH_MAC_DATA=str(data), BOSSRUSH_MAC_HEADLESS='1',
               BOSSRUSH_MAC_DIAGNOSTIC_SIZE='640x360', BOSSRUSH_MAC_TEST='war-pixels',
               BOSSRUSH_MAC_CASE_CONFIG=str(config))
    with (out / 'stdout.log').open('w') as log:
        process = subprocess.run([str(binary)], cwd=data, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=180)
    report_path = data / 'bossrush/User/war-pixels.json'
    report = json.loads(report_path.read_text()) if report_path.exists() else {}
    assert process.returncode == 0 and not render_errors(out / 'stdout.log')
    assert report.get('passed') and report.get('finished'), report.get('error')
    assert report['run_id'] == request['run_id'] and report['source_fingerprint'] == signature
    assert report['window'] == dict(visible=False, focused=False, activation_policy=2)
    bundled(app, frozen)
    screenshot = data / 'bossrush' / report['path']
    checks = []
    with Image.open(screenshot).convert('RGB') as image:
        for row in report['records']:
            width, height = row['size']
            lx, ly = row['reference']
            rx, ry = row['actual']
            reference = image.crop((lx, ly, lx + width, ly + height))
            actual = image.crop((rx, ry, rx + width, ry + height))
            difference = ImageChops.difference(reference, actual)
            maximum = max(high for _, high in difference.getextrema())
            checks.append(dict(mode=row['mode'],pixels=width * height, maximum_error=maximum))
            assert maximum <= 2, checks[-1]
    result = dict(passed=True, scope='macOS原生Metal，实际项目64像素ball_huge6与PC98预乘像素的同帧对照；原色、黑化、白化各4096像素，含自机所在的中间层；不代表所有缩放/滤波组合或完整关卡。',
                  request=request, report=report, checks=checks, binary_sha256=frozen['binary'],
                  screenshot=dict(path=str(screenshot),sha256=hashlib.sha256(screenshot.read_bytes()).hexdigest()),run=str(out))
    (out / 'verification.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
    print('Metal战记大玉/黑白合成：12288像素通过')


if __name__ == '__main__':
    main()
