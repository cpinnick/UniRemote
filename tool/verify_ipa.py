"""Check a physical-device Flutter release archive before local re-signing."""
import argparse
import plistlib
import stat
import struct
import zipfile
from pathlib import Path

def require(condition, message):
    if not condition:
        raise ValueError(message)

def device_binary(data, file_type):
    # The target builds only for arm64 iPhones. Frameworks may also carry arm64e.
    if data[:4] in (b'\xca\xfe\xba\xbe', b'\xca\xfe\xba\xbf'):
        wide = data[:4] == b'\xca\xfe\xba\xbf'
        count, = struct.unpack_from('>I', data, 4)
        for i in range(count):
            pos = 8 + i * (32 if wide else 20)
            cpu, = struct.unpack_from('>I', data, pos)
            if cpu == 0x0100000c:
                offset, length = struct.unpack_from('>QQ' if wide else '>II', data, pos + 8)
                return device_binary(data[offset:offset+length], file_type)
        return False
    if data[:4] != b'\xcf\xfa\xed\xfe':
        return False
    cpu, _, kind, commands = struct.unpack_from('<4I', data, 4)
    if cpu != 0x0100000c or kind != file_type:
        return False
    pos = 32
    for _ in range(commands):
        cmd, size = struct.unpack_from('<II', data, pos)
        if size < 8 or pos + size > len(data):
            return False
        if cmd == 0x32:  # LC_BUILD_VERSION: PLATFORM_IOS is 2, IOSSIMULATOR is 7.
            return struct.unpack_from('<I', data, pos + 8)[0] == 2
        if cmd == 0x25:  # LC_VERSION_MIN_IPHONEOS predates simulator arm64.
            return True
        pos += size
    return False

def verify(path):
    with zipfile.ZipFile(path) as ipa:
        names = set(ipa.namelist())
        require(ipa.testzip() is None, 'Corrupted IPA member.')
        require(all(n.startswith('Payload/') and '..' not in n.split('/') for n in names), 'Unexpected archive path.')
        bundles = [n for n in names if n.count('/') == 2 and n.endswith('.app/Info.plist')]
        require(len(bundles) == 1, 'Expected one application.')
        info = plistlib.loads(ipa.read(bundles[0]))
        require(info.get('CFBundleSupportedPlatforms') == ['iPhoneOS'], 'Expected an iPhoneOS build.')
        require(info.get('CFBundleDisplayName') == 'KrisKontroller' and info.get('CFBundlePackageType') == 'APPL', 'Wrong application.')
        require(info.get('CFBundleIdentifier') == 'app.uniremote.controller', 'Bundle identifier is incompatible with existing installations.')
        require((info.get('CFBundleShortVersionString'), info.get('CFBundleVersion')) == ('1.2.0', '4'), 'Unexpected release version or build number.')
        require(1 in info.get('UIDeviceFamily', []), 'iPhone is not a supported device.')
        require(info.get('NSLocalNetworkUsageDescription') and set(info.get('NSBonjourServices',[])) == {'_samsungmsf._tcp','_airplay._tcp','_viziocast._tcp','_googlecast._tcp'}, 'Unexpected release Bonjour permissions.')
        require(not info.get('NSAppTransportSecurity', {}).get('NSAllowsArbitraryLoads'), 'Unrestricted network exception.')
        base = bundles[0].rsplit('/',1)[0] + '/'
        require(base+'embedded.mobileprovision' not in names, 'Expected an unsigned package for local provisioning.')
        for member,kind in [(info['CFBundleExecutable'],2), ('Frameworks/App.framework/App',6), ('Frameworks/Flutter.framework/Flutter',6)]:
            full = base + member
            require(ipa.getinfo(full).external_attr >> 16 & stat.S_IXUSR, 'Executable permission missing: '+member)
            require(device_binary(ipa.read(full),kind), 'Expected an arm64 iOS Mach-O: '+member)
        require(any(n.endswith('/flutter_assets/assets/signal.webp') for n in names), 'Missing bundled screen artwork.')
        require(any(n.endswith('/flutter_assets/assets/kk-monogram.png') for n in names), 'Missing KK monogram.')
        require(not any(n.endswith(('.key','.p12','.pem')) for n in names), 'Unexpected private key material.')
    print('Verified arm64 iPhoneOS executable, Flutter frameworks, resources, permissions and ZIP integrity.')

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('ipa', type=Path)
    verify(parser.parse_args().ipa)
