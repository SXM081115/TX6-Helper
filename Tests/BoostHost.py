"""模拟子进程故障时保持控制管道开启，区分异常退出与应用主动停止。"""
import os
from pathlib import Path
import select
import subprocess
import tempfile

root = Path(__file__).resolve().parent.parent
host = root / 'TX Helper.app/Contents/MacOS/TXBoostHost'
with tempfile.TemporaryDirectory(dir=root/'Build') as temp:
    child = Path(temp)/'mock'
    child.write_text('#!/bin/sh\n[ "$1" = "--once" ] && [ "$2" = "on" ] || exit 67\necho "$$"\nexec /bin/sleep 5\n')
    child.chmod(0o700)
    with subprocess.Popen([host, child], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as p:
        try:
            assert select.select([p.stdout], [], [], 2)[0], 'Timeout running mock'
            pid = int(p.stdout.readline())
            assert p.poll() is None
        finally:
            p.stdin.close()
        assert p.wait(timeout=2) == 0
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            print("PASS: mock boost released on EOF")
        else:
            raise AssertionError("child still alive")
    child.write_text('#!/bin/sh\nexit 73\n')
    with subprocess.Popen([host, child], stdin=subprocess.PIPE) as p:
        assert p.wait(timeout=3) == 73
        print("PASS: mock error propagated")
