#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
MemoryMate 一键交付：自动签名 → hdc 安装 → 启动。加 --test 才跑 UI 自检。

用法（工程根目录，先编译成功）：
    python tools/verify_ui.py           # 默认：签名 + 装到手机 + 启动（不测试）
    python tools/verify_ui.py --test    # 额外跑 tools/selfcheck.py（用户说要测才用）

**默认不测试**：用户明确要求"测一下 / 回归"时才加 --test。平时交付到"能装到手机、能启动"即可。

前置：
  1. 已用 hvigorw assembleHap 编译出 entry-default-unsigned.hap
  2. 设备通过 hdc 连接（hdc list targets 能看到设备）
  3. HoKit 已生成调试证书（首次在 DevEco 点过一次 Run 即可）

原理：命令行编译的 HAP 未签名装不上。本脚本直接复用 HoKit 的
p12 / cer / p7b 调试签名材料自己签名，因此**不需要用户在 IDE 里点 Run**。
签名材料只读，不会改动 HoKit 或工程签名配置。
"""
import os
import subprocess
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
DEV = r"D:/Dev _Environment/DevEco_Studio/DevEco Studio"
JAVA = DEV + "/jbr/bin/java.exe"
HDC = DEV + "/sdk/default/openharmony/toolchains/hdc.exe"
HOKIT = os.environ.get('MEMOAI_HOKIT_HOME', r"D:/Software/HOKit").replace('\\', '/')
SIGN_JAR = HOKIT + '/resources/assets/tools/sign/libs/hap-sign-tool.jar'
CERT_DIR = os.environ.get(
    'MEMOAI_CERT_DIR',
    os.path.join(os.environ.get('LOCALAPPDATA', ''), 'ho-kit', 'sign')
).replace('\\', '/')
P12 = HOKIT + '/resources/assets/tools/sign/store/ho-kit.p12'
KEY_ALIAS = os.environ.get('MEMOAI_KEY_ALIAS', 'hokit')
BUNDLE = 'com.workbuddy.memorymate'
# 用户手机的无线调试地址。IP 已在路由器里锁死（DHCP 绑定），不会变；
# 端口每重开一次无线调试就换一个，所以只当兜底：连不上就是端口变了，去问用户，不要猜。
DEVICE_IP = '192.168.0.108'
DEVICE_PORT = '35751'
DEVICE_FALLBACK = DEVICE_IP + ':' + DEVICE_PORT


def load_sign_pwd():
    """密钥库密码只从环境变量或 tools/.sign.env 读取，不写进源码（仓库公开）。"""
    pwd = os.environ.get('MEMOAI_SIGN_PWD', '').strip()
    if pwd:
        return pwd
    env_file = os.path.join(os.path.dirname(os.path.abspath(__file__)), '.sign.env')
    if os.path.exists(env_file):
        with open(env_file, encoding='utf-8') as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith('#') or '=' not in line:
                    continue
                key, value = line.split('=', 1)
                if key.strip() in ('MEMOAI_SIGN_PWD', 'SIGN_PWD'):
                    return value.strip()
    return ''

UNSIGNED = os.path.join(ROOT, 'entry/build/default/outputs/default/entry-default-unsigned.hap')
SIGNED = os.path.join(ROOT, 'entry/build/default/outputs/default/entry-default-signed.hap')
REL_SIGNED = 'entry/build/default/outputs/default/entry-default-signed.hap'


def pick_target():
    """无线调试可能同时残留多个连接，必须显式 -t 指定设备，否则 hdc 报 need connect-key"""
    env = os.environ.get('HDC_TARGET', '')
    if env:
        return env
    r = subprocess.run([HDC, 'list', 'targets'], capture_output=True)
    out = ((r.stdout or b'') + (r.stderr or b'')).decode('utf-8', errors='replace')
    for line in out.splitlines():
        s = line.strip()
        if s and '[Empty]' not in s and not s.startswith('hdc'):
            return s
    return ''


TARGET = pick_target()


def ensure_device():
    """无线调试会掉线：安装前先 tconn，目标为空时重新探测一次"""
    global TARGET
    if not TARGET:
        TARGET = pick_target()
    if not TARGET:
        # 兜底连一次锁死的 IP + 上次的端口。端口失效时这里会失败、探测仍为空，
        # 后面自然会报「找不到设备」—— 那就该去问用户要新端口了。
        subprocess.run([HDC, 'tconn', DEVICE_FALLBACK], capture_output=True)
        TARGET = pick_target()
    if TARGET and ':' in TARGET:
        subprocess.run([HDC, 'tconn', TARGET], capture_output=True)


def hdc_args(args):
    """args 的第一个元素已经是 HDC 路径，替换它而不是再拼一遍"""
    if args and args[0] == HDC:
        return [HDC, '-t', TARGET] + list(args[1:]) if TARGET else list(args)
    return [HDC, '-t', TARGET] + list(args) if TARGET else [HDC] + list(args)


def run(args, cwd=ROOT):
    # 签名工具会输出 GBK 中文，不能用 text=True（默认 utf-8 会 UnicodeDecodeError）
    if args and args[0] == HDC:
        args = hdc_args(args)
    r = subprocess.run(args, cwd=cwd, capture_output=True)
    out = ((r.stdout or b'') + (r.stderr or b'')).decode('utf-8', errors='replace').strip()
    print('$', ' '.join(str(a) for a in args[:4]), '...')
    if out:
        print('\n'.join(out.splitlines()[-12:]))
    return r.returncode, out


def find_one(pattern):
    import glob
    hits = glob.glob(os.path.join(CERT_DIR, pattern))
    return hits[0] if hits else ''


def main():
    run_tests: bool = '--test' in sys.argv[1:]

    if not os.path.exists(UNSIGNED):
        print('未找到编译产物，先跑 assembleHap：', UNSIGNED)
        return 2

    cer = find_one('certs/*.cer')
    p7b = find_one('provisions/*.p7b')
    if not (cer and p7b and os.path.exists(P12) and os.path.exists(SIGN_JAR)):
        print('签名材料缺失：请先 DevEco 里点一次 Run 生成调试证书。')
        print('cer=%s p7b=%s p12=%s jar=%s' % (cer, p7b, P12, SIGN_JAR))
        return 2

    sign_pwd = load_sign_pwd()
    if not sign_pwd:
        print('缺少签名密钥库密码：设置环境变量 MEMOAI_SIGN_PWD，')
        print('或写入 tools/.sign.env（形如 MEMOAI_SIGN_PWD=xxxx，该文件已被 gitignore）。')
        return 2

    print('=== 1/3 自动签名（复用 HoKit 调试材料）===')
    rc, out = run([
        JAVA, '-jar', SIGN_JAR, 'sign-app',
        '-keyAlias', KEY_ALIAS,
        '-keyPwd', sign_pwd,
        '-keystorePwd', sign_pwd,
        '-signCode', '1',
        '-signAlg', 'SHA256withECDSA',
        '-mode', 'localSign',
        '-appCertFile', cer,
        '-profileFile', p7b,
        '-keystoreFile', P12,
        '-inFile', UNSIGNED,
        '-outFile', SIGNED,
    ])
    if rc != 0 or 'success' not in out.lower():
        print('签名失败')
        return 2

    print('=== 2/3 安装到真机（相对路径，hdc 不接受绝对路径）===')
    ensure_device()
    rc, out = run([HDC, 'app', 'install', '-r', REL_SIGNED])
    if 'successfully' not in out.lower():
        # 版本号被要求改回旧值时会撞上 9568263「install version downgrade」：
        # 加 -d 允许降级覆盖（不清数据），否则只能卸载重装、用户数据全丢。
        if 'downgrade' in out.lower():
            rc, out = run([HDC, 'app', 'install', '-r', '-d', REL_SIGNED])
    if 'successfully' not in out.lower():
        # 无线调试常见掉线：重连后再试一次
        ensure_device()
        rc, out = run([HDC, 'app', 'install', '-r', REL_SIGNED])
    if 'successfully' not in out.lower():
        print('安装失败')
        return 2

    # 装完必须 force-stop 再 start：不冷启会复用旧进程，看到的是上一版界面
    run([HDC, 'shell', 'aa force-stop %s' % BUNDLE])
    run([HDC, 'shell', 'power-shell', 'wakeup'])
    rc, out = run([HDC, 'shell', 'aa start -b %s -a EntryAbility' % BUNDLE])
    if 'successfully' not in out.lower():
        print('启动失败（设备可能锁屏，需手动亮屏一次）')
        return 2
    time.sleep(1.2)

    if not run_tests:
        print('=== 3/3 跳过自检（未加 --test）===')
        print('=== 完成：已装到手机并启动。需要回归时加 --test ===')
        return 0

    print('=== 3/3 运行 UI 自检 ===')
    return subprocess.call([sys.executable, os.path.join('tools', 'selfcheck.py')], cwd=ROOT)


if __name__ == '__main__':
    sys.exit(main())
