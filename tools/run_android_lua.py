#!/usr/bin/env python3
"""通过手机私有 Lua 控制台运行脚本；不附加调试器、不模拟触屏。"""
import argparse
import json
from pathlib import Path
import subprocess
import time
import uuid


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--adb', default='adb')
    parser.add_argument('--serial', required=True)
    parser.add_argument('--script', required=True, type=Path)
    parser.add_argument('--restart', action='store_true', help='初始化私有控制台后重新启动应用')
    parser.add_argument('--timeout', type=int, default=60)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    base = [args.adb, '-s', args.serial]
    package = 'org.bossrush.hd'
    console = 'files/bossrush/User/testing.lua'

    def adb(*words, data=None, check=True):
        return subprocess.run(base + list(words), input=data, capture_output=True, check=check)

    if args.restart:
        adb('shell', 'am', 'force-stop', package)
        adb('shell', 'run-as', package, 'mkdir', '-p', 'files/bossrush/User')
        adb('shell', 'run-as', package, 'tee', '-a', console, data=b'')
        adb('shell', 'am', 'start', '-n', package + '/.BossRushActivity')
        time.sleep(.7)
        deadline = time.monotonic() + args.timeout
        while time.monotonic() < deadline:
            log = adb('exec-out', 'run-as', package, 'cat', 'files/lstg_log.txt').stdout.decode('utf-8', 'replace')
            if 'BOSSRUSH_GAMEINIT: 完成' in log and 'BOSSRUSH_FRAME: 3' in log:
                break
            time.sleep(.3)
        else:
            raise TimeoutError('应用未完成初始化')
    token = uuid.uuid4().hex
    relative = 'snapshot/android-lua-' + token + '.json'
    code = args.script.read_text(encoding='utf-8-sig')
    # 单条完整命令追加到控制台，不覆盖用户已有命令；结果独立写入截图目录。
    payload = (
        'do local ok,message=xpcall(function() assert(loadstring(' + json.dumps(code, ensure_ascii=False) +
        ',"@adb-lua"))() end,debug.traceback); local f=assert(io.open(' + json.dumps(relative) +
        ',"wb")); f:write(require("cjson").encode({ok=ok,message=tostring(message)})); f:close() end\n'
    ).encode('utf-8')
    adb('shell', 'run-as', package, 'tee', '-a', console, data=payload)
    deadline = time.monotonic() + args.timeout
    while time.monotonic() < deadline:
        result = adb('exec-out', 'run-as', package, 'cat', 'files/bossrush/' + relative, check=False)
        if result.returncode == 0 and result.stdout.lstrip().startswith(b'{'):
            report = json.loads(result.stdout)
            if args.output:
                args.output.write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
            if not report['ok']:
                raise RuntimeError(report['message'])
            print('手机 Lua 脚本执行完成：' + token)
            return
        time.sleep(.2)
    raise TimeoutError('未收到 Lua 执行结果；请确认已安装私有控制台修复并完成初始化')


if __name__ == '__main__':
    main()
