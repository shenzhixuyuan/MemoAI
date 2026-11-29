#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
连发两条消息的回归验证：确认「第二轮对话」也能出内容（不会只留一个空气泡）。

用法（工程根目录）：python tools/chat_two_turn.py
前置：App 已安装、设备已解锁、hdc 可连（脚本自己 tconn）。
输出：每轮的等待耗时、气泡文字、截图 selfcheck/turn1.jpeg / turn2.jpeg
"""
import json
import os
import re
import subprocess
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
DEV = r"D:/Dev _Environment/DevEco_Studio/DevEco Studio"
HDC = DEV + "/sdk/default/openharmony/toolchains/hdc.exe"
BUNDLE = 'com.workbuddy.memorymate'
OUT = os.path.join(ROOT, 'selfcheck')
os.makedirs(OUT, exist_ok=True)


def detect_target():
    """设备地址会变（无线调试端口随机）：环境变量 MM_TARGET 优先，否则取当前连着的第一个"""
    env = os.environ.get('MM_TARGET', '').strip()
    if env:
        return env
    r = subprocess.run([HDC, 'list', 'targets'], cwd=ROOT, capture_output=True)
    txt = ((r.stdout or b'') + (r.stderr or b'')).decode('utf-8', errors='replace')
    for line in txt.splitlines():
        line = line.strip()
        if line and 'Empty' not in line:
            return line
    return '192.168.0.108:40425'


TARGET = detect_target()


def hdc(*args):
    r = subprocess.run([HDC] + list(args), cwd=ROOT, capture_output=True)
    return ((r.stdout or b'') + (r.stderr or b'')).decode('utf-8', errors='replace').strip()


def ensure_conn():
    hdc('tconn', TARGET)


def dump(tag):
    dev = '/data/local/tmp/mm_%s.json' % tag
    local = os.path.join('selfcheck', 'layout_%s.json' % tag)
    ensure_conn()
    out = hdc('shell', 'uitest dumpLayout -p %s' % dev)
    if 'saved' not in out:
        return None
    hdc('file', 'recv', dev, local)
    p = os.path.join(ROOT, local)
    if not os.path.exists(p):
        return None
    with open(p, encoding='utf-8') as f:
        return json.load(f)


def nodes(tree):
    res = []
    def w(n):
        res.append(n)
        for c in n.get('children', []):
            w(c)
    w(tree)
    return res


def find(tree, pred):
    for n in nodes(tree):
        if pred(n.get('attributes', {})):
            return n
    return None


def bounds(a):
    m = re.findall(r'\d+', a.get('bounds', '') or '')
    return tuple(map(int, m)) if len(m) == 4 else None


def center(a):
    b = bounds(a)
    return (b[0] + b[2]) // 2, (b[1] + b[3]) // 2


def click(x, y):
    ensure_conn()
    hdc('shell', 'uitest uiInput click %d %d' % (x, y))
    time.sleep(0.6)


def find_send(tree, input_attr):
    """发送键是图标按钮（Image），不再有「发送」文字：取输入框右侧、同一水平线的最右图标"""
    b = bounds(input_attr)
    if b is None:
        return None
    cy = (b[1] + b[3]) // 2
    cands = []
    for n in nodes(tree):
        a = n.get('attributes', {})
        if a.get('type') != 'Image':
            continue
        bb = bounds(a)
        if bb is None:
            continue
        w = bb[2] - bb[0]
        ccy = (bb[1] + bb[3]) // 2
        if bb[0] >= b[2] - 8 and abs(ccy - cy) <= 40 and 60 <= w <= 200:
            cands.append((bb[2], a))
    return max(cands)[1] if cands else None


def shot(tag):
    ensure_conn()
    hdc('shell', 'snapshot_display -f /data/local/tmp/%s.jpeg' % tag)
    hdc('file', 'recv', '/data/local/tmp/%s.jpeg' % tag, 'selfcheck/%s.jpeg' % tag)


def chat_texts(tree):
    """只看本应用窗口内、消息区里的文字（排除状态栏/标题/输入框/导航/按钮）"""
    out = []
    for n in nodes(tree):
        a = n.get('attributes', {})
        bn = a.get('bundleName', '')
        if bn and bn != BUNDLE:
            continue
        t = (a.get('text') or '').strip()
        if not t or a.get('type') == 'TextInput':
            continue
        if t in ('记忆伙伴', '清空', '发送', '停止', '对话', '便签', '我的', '播放', '停止播放', '正在思考…'):
            continue
        out.append(t)
    return out


def ask(text, tag):
    """发一条消息并等到出现 AI 回复；返回 (耗时秒, 回复文本)"""
    tree = dump(tag + '_before')
    if tree is None:
        return -1, '(dump 失败)'
    ti = find(tree, lambda a: a.get('type') == 'TextInput')
    if ti is None:
        return -1, '(找不到输入框)'
    click(*center(ti['attributes']))
    ensure_conn()
    hdc('shell', 'uitest uiInput inputText %d %d %s' % (center(ti['attributes'])[0],
                                                        center(ti['attributes'])[1], text))
    time.sleep(0.8)
    tree = dump(tag + '_typed')
    send = find_send(tree, ti['attributes'])
    if send is None:
        return -1, '(找不到发送按钮)'
    click(*center(send))
    before = set(chat_texts(tree))
    t0 = time.time()
    while time.time() - t0 < 75:
        time.sleep(3)
        tree = dump(tag + '_wait')
        if tree is None:
            continue
        fresh = [t for t in chat_texts(tree)
                 if t not in before and t != text and len(t) >= 8 and not t.startswith('正在')]
        if fresh:
            shot(tag)
            return round(time.time() - t0, 1), ' | '.join(f[:60] for f in fresh)
    shot(tag + '_timeout')
    return -1, '(75 秒内没有任何回复)'


def main():
    ensure_conn()
    hdc('shell', 'power-shell wakeup')
    hdc('shell', 'aa start -b %s -a EntryAbility' % BUNDLE)
    time.sleep(3)
    ensure_conn()
    hdc('shell', 'uitest uiInput click 630 800')  # 关掉可能残留的弹窗焦点
    time.sleep(1)

    t1, r1 = ask('你是谁', 'turn1')
    print('第 1 轮：%ss  %s' % (t1, r1))
    t2, r2 = ask('明天天气怎么样', 'turn2')
    print('第 2 轮：%ss  %s' % (t2, r2))

    ok = t1 > 0 and t2 > 0
    print('结论：' + ('PASS 两轮都出内容' if ok else 'FAIL 有轮次没出内容'))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
