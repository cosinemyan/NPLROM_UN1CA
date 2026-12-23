#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Signed updater metadata. Private publisher key lives outside the checkout."""
import base64, hashlib, json, os, pathlib, subprocess, sys, zipfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
TRUST = ROOT / 'unica/mods/settings/ota/trust.der'
# Builds often run under sudo; the key belongs to the invoking user, not root.
_HOME = pathlib.Path(os.path.expanduser(f"~{os.environ['SUDO_USER']}")) if os.environ.get('SUDO_USER') else pathlib.Path.home()
KEY = pathlib.Path(os.environ.get('UNICA_OTA_SIGNING_KEY', str(_HOME / '.config/unica/ota-signing.pem')))
SUPPORTED = ('dm1q', 'dm2q', 'dm3q')


def ensure_key():
    if not KEY.exists():
        if TRUST.exists():
            raise ValueError('Publisher key missing; restore the original OTA signing key')
        KEY.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            ['openssl', 'genpkey', '-algorithm', 'RSA', '-pkeyopt', 'rsa_keygen_bits:3072', '-out', str(KEY)],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        KEY.chmod(0o600)
    public = subprocess.check_output(['openssl', 'pkey', '-in', str(KEY), '-pubout', '-outform', 'DER'])
    if TRUST.exists() and TRUST.read_bytes() != public:
        raise ValueError('Publisher key does not match the ROM updater trust key')
    if not TRUST.exists():
        TRUST.parent.mkdir(parents=True, exist_ok=True)
        TRUST.write_bytes(public)
    return public


def envelope(payload):
    ensure_key()
    raw = json.dumps(payload, sort_keys=True, separators=(',', ':')).encode()
    signature = subprocess.run(
        ['openssl', 'dgst', '-sha256', '-sign', str(KEY)],
        input=raw, capture_output=True, check=True,
    ).stdout
    return json.dumps(
        {'payload': base64.b64encode(raw).decode(), 'signature': base64.b64encode(signature).decode()},
        separators=(',', ':'),
    ).encode()


def props(z):
    return dict(line.split('=', 1) for line in z.read('build_info.txt').decode().splitlines() if '=' in line)


def hash_stream(stream):
    digest = hashlib.sha256()
    while chunk := stream.read(1024 * 1024):
        digest.update(chunk)
    return digest.hexdigest()


def package(directory, old, new):
    with zipfile.ZipFile(old) as source_zip, zipfile.ZipFile(new) as target_zip:
        source, target = props(source_zip), props(target_zip)
    device = target.get('device', '')
    if device not in SUPPORTED or source.get('device') != device:
        raise ValueError('OTA source and target must be the same supported device')
    metadata = {
        'schema': 1,
        'device': device,
        'base_timestamp': source['timestamp'],
        'target_timestamp': target['timestamp'],
        'base_version': source['version'],
        'target_version': target['version'],
        'entries': {},
    }
    for path in sorted(directory.rglob('*')):
        if not path.is_file():
            continue
        name = path.relative_to(directory).as_posix()
        if name in ('unica/ota/update.json', 'unica/ota/update.properties'):
            continue
        with path.open('rb') as stream:
            metadata['entries'][name] = hash_stream(stream)
    # Properties must be covered by the signature as recovery uses these fields.
    props_path = directory / 'unica/ota/update.properties'
    props_path.parent.mkdir(parents=True, exist_ok=True)
    props_path.write_text(
        'device=' + device + '\n'
        'base_timestamp=' + metadata['base_timestamp'] + '\n'
        'target_timestamp=' + metadata['target_timestamp'] + '\n'
    )
    metadata['entries']['unica/ota/update.properties'] = hashlib.sha256(props_path.read_bytes()).hexdigest()
    (props_path.parent / 'update.json').write_bytes(envelope(metadata))


def sidecar(archive):
    with zipfile.ZipFile(archive) as archive_zip:
        inner = json.loads(archive_zip.read('unica/ota/update.json'))
        payload = json.loads(base64.b64decode(inner['payload']))
    payload.pop('entries')
    payload.update(filename=archive.name, size=archive.stat().st_size)
    with archive.open('rb') as stream:
        payload['sha256'] = hash_stream(stream)
    output = pathlib.Path(str(archive) + '.ota.json')
    with output.open('xb') as handle:
        handle.write(envelope(payload))
    print('Signed Drive catalog record: ' + str(output))


if __name__ == '__main__':
    if sys.argv[1] == 'key':
        ensure_key()
    elif sys.argv[1] == 'package':
        package(*(pathlib.Path(path) for path in sys.argv[2:]))
    elif sys.argv[1] == 'sidecar':
        sidecar(pathlib.Path(sys.argv[2]))
