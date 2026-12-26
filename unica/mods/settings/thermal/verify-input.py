#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Verify the inspected SDHMS policy contract on a decoded SDHMS APK.

Firmware-update proof: instead of pinning one APK SHA-256 (which changes on
every Samsung rebuild even when SDHMS logic is identical), this checks the
exact behaviour Relax SDHMS relies on and fails closed if any of it moved:

  * persistent application in process com.sec.android.sdhms
  * n5/i0.b:Z is written only by n5/i0.<clinit>, as
    new File(<decoded path>).exists() with path
    /data/data/com.sec.android.sdhms/ssrm.disable
  * settings/k.g() is the singleton getter, k.l() returns k.c:Z unchanged
  * settings/k.n(Context, Handler) branches on n5/i0.b to the ssrm_default
    list, keeps the DEFAULT-policy fallback that clears k.c, and contains
    the single `:goto_3 / if-eqz p2, :cond_6` completion hook anchor
  * k.k(Context) still resolves the ssrm_default asset
  * the Relax receiver/hook is not already present

Usage: verify-input.py DECODED_SDHMS_DIR
"""
from pathlib import Path
import re
import sys

MARKER = '/data/data/com.sec.android.sdhms/ssrm.disable'
ANCHOR = '    :goto_3\n    if-eqz p2, :cond_6\n'


def fail(reason):
    raise SystemExit('Relax SDHMS: SDHMS policy contract changed (' + reason
                     + '); review the policy ABI and persistent restart path before enabling')


def method(text, signature):
    match = re.search(r'^\.method [^\n]*' + re.escape(signature) + r'\n(.*?)^\.end method',
                      text, re.M | re.S)
    if not match:
        fail('missing ' + signature)
    return match.group(1)


def code(body):
    return [line.strip() for line in body.splitlines()
            if line.strip() and not line.strip().startswith(('.line', '.locals', '.registers'))]


def smali_files(root):
    for folder in sorted(root.glob('smali*')):
        yield from folder.rglob('*.smali')


def main():
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    root = Path(sys.argv[1])
    if not root.is_dir():
        fail('decoded APK not found: ' + str(root))

    manifest = (root / 'AndroidManifest.xml').read_text(encoding='utf-8')
    application = re.search(r'<application\b[^>]*>', manifest)
    if (not application or 'android:persistent="true"' not in application.group(0)
            or 'android:process="com.sec.android.sdhms"' not in application.group(0)):
        fail('persistent process')
    if 'io.mesalabs.unica.thermal' in manifest:
        fail('already patched manifest')

    k_path = root / 'smali/com/sec/android/sdhms/settings/k.smali'
    i0_path = root / 'smali/n5/i0.smali'
    f1_path = root / 'smali/n5/f1.smali'
    for path in (k_path, i0_path, f1_path):
        if not path.is_file():
            fail('missing ' + path.relative_to(root).as_posix())
    k = k_path.read_text(encoding='utf-8')
    i0 = i0_path.read_text(encoding='utf-8')
    f1 = f1_path.read_text(encoding='utf-8')

    # k.g(): synchronized singleton getter.
    g = method(k, 'static declared-synchronized g()Lcom/sec/android/sdhms/settings/k;')
    if 'sget-object v1, Lcom/sec/android/sdhms/settings/k;->e:Lcom/sec/android/sdhms/settings/k;' not in g \
            or 'invoke-direct {v1}, Lcom/sec/android/sdhms/settings/k;-><init>()V' not in g:
        fail('k.g singleton')

    # k.l(): returns the "policy parsed" flag unchanged.
    if code(method(k, 'public l()Z')) != ['iget-boolean p0, p0, Lcom/sec/android/sdhms/settings/k;->c:Z',
                                          'return p0']:
        fail('k.l parsed flag')

    # k.n(): policy selection + completion hook anchor.
    n = method(k, 'public n(Landroid/content/Context;Landroid/os/Handler;)V') + '.end method'
    if 'RelaxPolicyReceiver' in k:
        fail('already patched k.smali')
    if k.count(ANCHOR) != 1 or n.count(ANCHOR) != 1:
        fail('policy completion hook anchor')
    for needle in ('sget-boolean v0, Ln5/i0;->b:Z',
                   'invoke-direct {p0, p1}, Lcom/sec/android/sdhms/settings/k;->h(Landroid/content/Context;)Ljava/util/List;',
                   'const/4 v2, 0x1\n\n    iput-boolean v2, p0, Lcom/sec/android/sdhms/settings/k;->c:Z',
                   'const/4 p2, 0x0\n\n    iput-boolean p2, p0, Lcom/sec/android/sdhms/settings/k;->c:Z',
                   'const-string p2, "Fails to parse DEFAULT policy XML."',
                   'iget-boolean p1, p0, Lcom/sec/android/sdhms/settings/k;->c:Z'):
        if needle not in n:
            fail('k.n policy flow: ' + needle.split('\n')[0])
    if n.index('sget-boolean v0, Ln5/i0;->b:Z') > n.index(ANCHOR):
        fail('k.n marker branch order')

    if '"ssrm_default"' not in method(k, 'public k(Landroid/content/Context;)V'):
        fail('k.k ssrm_default asset')

    # n5/i0.b: marker existence, written only in n5/i0.<clinit>.
    if not re.search(r'^\.field public static b:Z(?: = false)?\s*$', i0, re.M):
        fail('n5/i0.b field')
    writers = [path for path in smali_files(root)
               if re.search(r'sput-boolean \w+, Ln5/i0;->b:Z', path.read_text(encoding='utf-8', errors='replace'))]
    if writers != [i0_path]:
        fail('n5/i0.b writers: ' + ', '.join(p.relative_to(root).as_posix() for p in writers))
    clinit = method(i0, 'static constructor <clinit>()V')
    sputs = re.findall(r'sput-boolean (\w+), Ln5/i0;->b:Z', clinit)
    if len(sputs) != 1:
        fail('n5/i0.b assignment count')
    window = re.search(r'fill-array-data (\w+), (:array_\w+)\n\s*'
                       r'invoke-static \{\1\}, Ln5/f1;->N\(\[I\)Ljava/lang/String;\n\s*'
                       r'move-result-object \1\n\s*'
                       r'invoke-direct \{(\w+), \1\}, Ljava/io/File;-><init>\(Ljava/lang/String;\)V\n\s*'
                       r'invoke-virtual \{\3\}, Ljava/io/File;->exists\(\)Z\n\s*'
                       r'move-result \3\n\s*'
                       r'sput-boolean \3, Ln5/i0;->b:Z', clinit)
    if not window:
        fail('n5/i0.b marker existence check')

    # Decode the obfuscated path with n5/f1.N's XOR key.
    decoder = code(method(f1, 'public static N([I)Ljava/lang/String;'))
    keys = [line for line in decoder if line.startswith('xor-int/lit8')]
    if len(keys) != 1 or len(decoder) > 16:
        fail('n5/f1.N string decoder')
    key = int(keys[0].rsplit(',', 1)[1].strip(), 16)
    array = re.search(r'^\s*' + re.escape(window.group(2)) + r'\n\s*\.array-data 4\n(.*?)\n\s*\.end array-data',
                      i0, re.M | re.S)
    if not array:
        fail('n5/i0 marker path data')
    path = ''.join(chr(int(value, 16) ^ key) for value in re.findall(r'-?0x[0-9a-f]+', array.group(1)))
    if path != MARKER:
        fail('marker path is ' + repr(path))

    print('Relax SDHMS: SDHMS policy contract matches the inspected ABI')


if __name__ == '__main__':
    main()
