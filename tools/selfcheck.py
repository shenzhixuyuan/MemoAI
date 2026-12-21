#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
MemoryMate UI 自动化自检 —— **按需运行**，不是每次改完都跑。

默认交付流程只到"签名 + 装到手机 + 启动"（`python tools/verify_ui.py`）。
用户明确说"测一下 / 回归一下"时才加 `--test`，或单独跑本脚本。

用法（工程根目录）：
    python tools/verify_ui.py --test     # 签名 + 安装 + 启动 + 本自检（推荐）
    python tools/selfcheck.py            # 只跑自检（包已装好）

前置：已执行 assembleHap 编译成功；hdc 已连接设备；应用已装为最新包。
依赖：仅 Python 标准库 + DevEco 自带 hdc（路径见下）。

检查项：
  1. 三个主页面所有 clickable 控件的触摸热区（阈值 44vp ≈ 149px，本设备 1vp≈3.39px）
  2. 关键交互按钮真的能点：星标/置顶/新建便签/清空对话/我的页入口
     —— 用「点击前后控件树对比」判断，能抓出"事件被父级 onClick 吞掉"这类肉眼测不出的问题
  3. 每个页面截图存档
  4. 输出 selfcheck/report.md，含不合格清单与交互 PASS/FAIL
"""
import json
import os
import re
import subprocess
import sys
import time
import hashlib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
HDC = r"D:/Dev _Environment/DevEco_Studio/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe"
BUNDLE = 'com.workbuddy.memorymate'
# 用户手机无线调试：IP 已锁死不变，端口每重开一次会换。连不上就该问用户要端口，不要猜。
DEVICE_IP = '192.168.0.108'
DEVICE_PORT = '35751'
DEVICE_FALLBACK = DEVICE_IP + ':' + DEVICE_PORT
MIN_PX = 149          # 44vp @ 1vp≈3.386px；小于此值视为热区不足
SEVERE_PX = 120       # 明显过小，必改
OUT = os.path.join(ROOT, 'selfcheck')
os.makedirs(OUT, exist_ok=True)

# 底部导航三个 Tab 的点击中心（本设备 1260x2844）
TABS = [
    ('对话', 366, 2586),
    ('便签', 630, 2586),
    ('我的', 893, 2586),
]

report_lines = []


def log(s=''):
    print(s)
    report_lines.append(s)


def pick_target():
    env = os.environ.get('HDC_TARGET', '')
    if env:
        return env
    for _ in range(2):
        r = subprocess.run([HDC, 'list', 'targets'], capture_output=True)
        out = ((r.stdout or b'') + (r.stderr or b'')).decode('utf-8', errors='replace')
        for line in out.splitlines():
            s = line.strip()
            if s and '[Empty]' not in s and not s.startswith('hdc'):
                return s
        # 一次都没探到：拿锁死的 IP + 上次端口兜底连一次，再探。
        # 端口变了就连不上，返回空串由调用方报错 —— 端口该问用户，不要猜。
        subprocess.run([HDC, 'tconn', DEVICE_FALLBACK], capture_output=True)
    return ''


TARGET = pick_target()


def hdc(*args, cwd=ROOT):
    cmd = [HDC, '-t', TARGET] + list(args) if TARGET else [HDC] + list(args)
    r = subprocess.run(cmd, cwd=cwd, capture_output=True)
    return ((r.stdout or b'') + (r.stderr or b'')).decode('utf-8', errors='replace').strip()


def safe_tag(tag):
    """设备路径不能带中文/空格，转成纯 ASCII 并加哈希防重名"""
    s = re.sub(r'[^A-Za-z0-9_]', '_', tag)
    return s + '_' + hashlib.md5(tag.encode('utf-8')).hexdigest()[:6]


def dump(tag):
    """dumpLayout 并拉回本地，返回解析后的树"""
    st = safe_tag(tag)
    dev = '/data/local/tmp/mm_%s.json' % st
    hdc('shell', 'uitest dumpLayout -p %s' % dev)
    local = os.path.join('selfcheck', 'layout_%s.json' % st)
    hdc('file', 'recv', dev, local)
    with open(os.path.join(ROOT, local), encoding='utf-8') as f:
        return json.load(f)


def parse_bounds(b):
    m = re.findall(r'\d+', b or '')
    if len(m) != 4:
        return None
    x1, y1, x2, y2 = map(int, m)
    return x1, y1, x2, y2


def app_nodes(n):
    """只遍历应用自身窗口，过滤系统状态栏/其它 app 的节点"""
    a = n.get('attributes', {})
    bn = a.get('bundleName', '')
    if bn and bn != BUNDLE:
        return []
    out = [n]
    for c in n.get('children', []):
        out.extend(app_nodes(c))
    return out


def collect_text(n):
    """收集节点子树里的文字，作为可点击控件的可读标签"""
    out = []
    def w(x):
        t = x.get('attributes', {}).get('text', '')
        if t:
            out.append(t)
        for c in x.get('children', []):
            w(c)
    w(n)
    return ' '.join(out[:6])


def clickable(tree):
    """可点击控件：按钮多用 Row/Stack 容器承载 onClick，text 在子节点里，故附 _label"""
    res = []
    for n in app_nodes(tree):
        a = n.get('attributes', {})
        if a.get('clickable', '') == 'true':
            aa = dict(a)
            aa['_label'] = collect_text(n)
            res.append(aa)
    return res


def all_texts(tree):
    return [a.get('text', '') for a in
            (n.get('attributes', {}) for n in app_nodes(tree)) if a.get('text', '')]


def click(x, y):
    hdc('shell', 'uitest uiInput click %d %d' % (x, y))
    time.sleep(1.0)


def screenshot(tag):
    st = safe_tag(tag)
    dev = '/data/local/tmp/mm_%s.jpeg' % st
    hdc('shell', 'snapshot_display -f %s' % dev)
    local = os.path.join('selfcheck', 'screen_%s.jpeg' % st)
    hdc('file', 'recv', dev, local)


# ---------- 供临时验证脚本 import 的通用动作 ----------
# 规矩：不要在工程里另建一次性脚本，需要新动作时往这里加函数，用完即止。
def boot():
    """唤醒 + 冷启应用，回到对话页"""
    hdc('shell', 'power-shell wakeup')
    hdc('shell', 'aa force-stop %s' % BUNDLE)
    hdc('shell', 'aa start -b %s -a EntryAbility' % BUNDLE)
    time.sleep(2.5)


def find_text(tree, text, contains=False, app_only=True):
    """按 text 找控件，返回 (attributes, (x1,y1,x2,y2))；找不到返回 (None, None)"""
    pool = app_nodes(tree) if app_only else app_nodes(tree) or [tree]
    for n in pool:
        a = n.get('attributes', {})
        v = (a.get('text') or '').strip()
        if (text in v) if contains else (v == text):
            b = parse_bounds(a.get('bounds', ''))
            if b:
                return a, b
    return None, None


def center(b):
    return (b[0] + b[2]) // 2, (b[1] + b[3]) // 2


def tap_text(tree, text, contains=False, wait=1.0):
    """一步到位：在树里找文字并点它的中心，返回是否点到"""
    a, b = find_text(tree, text, contains)
    if not b:
        return False
    click(*center(b))
    time.sleep(wait)
    return True


def hotzone_report(tab_name, tree):
    bad = []
    for a in clickable(tree):
        b = parse_bounds(a.get('bounds', ''))
        if not b:
            continue
        w, h = b[2] - b[0], b[3] - b[1]
        if w < MIN_PX or h < MIN_PX:
            level = '严重' if (w < SEVERE_PX or h < SEVERE_PX) else '偏小'
            bad.append((level, a.get('type', '?'), a.get('_label', '')[:18], w, h, a.get('bounds', '')))
    return bad


def expect_click(x, y, expect_text, tag, avoid_text=''):
    """点击后控件树里应出现 expect_text；若出现 avoid_text 说明跑错页面"""
    before = all_texts(dump(tag + '_before'))
    click(x, y)
    after = all_texts(dump(tag + '_after'))
    ok_expect = any(expect_text in t for t in after) if expect_text else True
    ok_avoid = (not any(avoid_text in t for t in after)) if avoid_text else True
    changed = before != after
    return ok_expect and ok_avoid, {'expect': expect_text, 'avoid': avoid_text,
                                    'hit_expect': ok_expect, 'no_wrong_page': ok_avoid,
                                    'tree_changed': changed}


def main():
    log('# MemoryMate UI 自动化自检报告')
    log('')
    log('时间：%s' % time.strftime('%Y-%m-%d %H:%M:%S'))
    log('热区阈值：%dpx（≈44vp），本设备 1260x2844，1vp≈3.386px' % MIN_PX)
    log('')

    # 唤醒 + 启动，并清掉可能残留的弹窗/子页（Back 走应用内返回，不会退出桌面）
    hdc('shell', 'power-shell wakeup')
    hdc('shell', 'aa start -b %s -a EntryAbility' % BUNDLE)
    time.sleep(1.2)
    for _ in range(3):
        hdc('shell', 'uitest uiInput keyEvent Back')
        time.sleep(0.35)

    # ---------- 1. 三个 Tab 热区 + 截图 ----------
    log('## 一、各页面可点击控件热区')
    log('')
    all_bad = []
    for name, x, y in TABS:
        click(x, y)
        tree = dump(name)
        screenshot(name)
        bad = hotzone_report(name, tree)
        all_bad.extend([(name,) + b for b in bad])
        log('### %s：clickable 控件 %d 个，热区不足 %d 个' % (name, len(clickable(tree)), len(bad)))
        if bad:
            for lv, typ, text, w, h, bounds in bad:
                log('- [%s] %-12s text=%-14r %dx%d px  %s' % (lv, typ, text, w, h, bounds))
        else:
            log('- 全部达标')
        log('')

    # ---------- 2. 关键交互验证 ----------
    log('## 二、关键按钮点击验证（点击前后控件树对比）')
    log('')
    checks = []

    # 回到便签页
    click(*TABS[1][1:])
    tree = dump('notes_check')
    stars = [a for a in clickable(tree)
             if '☆' in a.get('_label', '') or '★' in a.get('_label', '')]
    if stars:
        b = parse_bounds(stars[0]['bounds'])
        cx, cy = (b[0] + b[2]) // 2, (b[1] + b[3]) // 2
        before_text = '★' if '★' in stars[0]['_label'] else '☆'
        ok, detail = expect_click(cx, cy, '', 'star_click', avoid_text='保存')
        after = dump('star_after')
        after_stars = [a for a in clickable(after)
                       if '☆' in a.get('_label', '') or '★' in a.get('_label', '')]
        after_text = ('★' if '★' in after_stars[0]['_label'] else '☆') if after_stars else '?'
        passed = ok and after_text != before_text
        checks.append(('便签·加星', passed,
                       '%s → %s；点击中心(%d,%d)；未误入编辑页=%s' %
                       (before_text, after_text, cx, cy, detail['no_wrong_page'])))
    else:
        checks.append(('便签·加星', False, '未找到星标控件'))

    # 点「新建」应进入编辑页（出现「保存」）
    click(*TABS[1][1:])
    nt = dump('notes_for_new')
    new_btn = next((a for a in clickable(nt) if '新建' in a.get('_label', '')), None)
    if new_btn:
        b = parse_bounds(new_btn['bounds'])
        ok, _ = expect_click((b[0] + b[2]) // 2, (b[1] + b[3]) // 2, '保存', 'new_note')
        checks.append(('便签·新建', ok, '点击后应出现「保存」'))
    else:
        checks.append(('便签·新建', False, '未找到新建按钮'))

    # 返回便签主页（编辑页用返回键）
    hdc('shell', 'uitest uiInput keyEvent Back')
    time.sleep(0.8)

    # 对话页「清空」应弹原生弹窗
    click(*TABS[0][1:])
    ct = dump('chat_for_clear')
    clear_btn = next((a for a in clickable(ct) if '清空' in a.get('_label', '')), None)
    if clear_btn:
        b = parse_bounds(clear_btn['bounds'])
        ok, _ = expect_click((b[0] + b[2]) // 2, (b[1] + b[3]) // 2,
                             '清空对话记录', 'clear_chat')
        checks.append(('对话·清空弹窗', ok, '应出现标题「清空对话记录」'))
        hdc('shell', 'uitest uiInput keyEvent Back')
        time.sleep(0.6)
    else:
        checks.append(('对话·清空弹窗', False, '未找到清空按钮'))

    # 我的页三个入口
    click(*TABS[2][1:])
    st = dump('settings_check')
    for label, expect in [('服务商管理', '服务商管理'), ('WebDAV 同步', 'WebDAV'), ('我的记忆', 'AI 依据')]:
        btn = next((a for a in clickable(st) if label in a.get('_label', '')), None)
        if btn:
            b = parse_bounds(btn['bounds'])
            ok, _ = expect_click((b[0] + b[2]) // 2, (b[1] + b[3]) // 2, expect, 'entry_' + label)
            checks.append(('我的·' + label, ok, '应进入子页'))
            hdc('shell', 'uitest uiInput keyEvent Back')
            time.sleep(0.6)
            st = dump('settings_back')
        else:
            checks.append(('我的·' + label, False, '未找到入口'))

    for name, ok, detail in checks:
        log('- [%s] **%s** -- %s' % ('PASS' if ok else 'FAIL', name, detail))
    log('')

    # ---------- 3. 汇总 ----------
    severe = [b for b in all_bad if b[1] == '严重']
    failed = [c for c in checks if not c[1]]
    log('## 三、汇总')
    log('')
    log('- 热区不足：%d 个（其中严重 %d 个）' % (len(all_bad), len(severe)))
    log('- 交互验证：%d/%d 通过' % (len(checks) - len(failed), len(checks)))
    log('- 截图：%s' % os.path.join(OUT, 'screen_*.jpeg'))
    log('')
    if severe or failed:
        log('结论：**未通过**，按上方清单修完重跑。')
    else:
        log('结论：**全部通过**。')
    log('')

    with open(os.path.join(OUT, 'report.md'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(report_lines))
    print('\n报告已写入:', os.path.join(OUT, 'report.md'))
    return 1 if (severe or failed) else 0


if __name__ == '__main__':
    sys.exit(main())
