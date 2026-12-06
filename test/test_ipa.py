import io
import plistlib
from pathlib import Path
import struct
import sys
import unittest
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tool'))
from verify_ipa import verify

def macho(platform, kind):
    return struct.pack('<8I6I', 0xfeedfacf, 0x0100000c, 0, kind, 1, 24, 0, 0, 0x32, 24, platform, 0, 0, 0)

def fixture(platform=2, execute=True, art=True, identifier='app.uniremote.controller'):
    dest = io.BytesIO()
    with zipfile.ZipFile(dest, 'w') as out:
        prefix = 'Payload/Runner.app/'
        info = {'CFBundleSupportedPlatforms':['iPhoneOS'], 'CFBundleDisplayName':'KrisKontroller',
                'CFBundleIdentifier':identifier,'CFBundleShortVersionString':'1.2.0','CFBundleVersion':'4',
                'CFBundlePackageType':'APPL','UIDeviceFamily':[1],'NSLocalNetworkUsageDescription':'Fixture',
                'NSBonjourServices':['_samsungmsf._tcp','_airplay._tcp','_viziocast._tcp','_googlecast._tcp'],'CFBundleExecutable':'Runner'}
        out.writestr(prefix+'Info.plist', plistlib.dumps(info,fmt=plistlib.FMT_BINARY))
        for name,kind in [('Runner',2),('Frameworks/App.framework/App',6),('Frameworks/Flutter.framework/Flutter',6)]:
            entry = zipfile.ZipInfo(prefix+name)
            entry.external_attr = (0o100755 if execute else 0o100644) << 16
            out.writestr(entry, macho(platform,kind))
        if art:
            out.writestr(prefix+'Frameworks/App.framework/flutter_assets/assets/signal.webp', b'fixture')
        out.writestr(prefix+'Frameworks/App.framework/flutter_assets/assets/kk-monogram.png', b'fixture')
    dest.seek(0)
    return dest

class IPAValidationTests(unittest.TestCase):
    def test_device_layout(self):
        verify(fixture())
    def test_rejects_changed_update_identity(self):
        with self.assertRaisesRegex(ValueError,'Bundle identifier'):
            verify(fixture(identifier='invalid.fixture'))
    def test_rejects_arm64_simulator_binary(self):
        with self.assertRaisesRegex(ValueError,'Mach-O'):
            verify(fixture(platform=7))
    def test_rejects_lost_executable_mode(self):
        with self.assertRaisesRegex(ValueError,'permission'):
            verify(fixture(execute=False))
    def test_rejects_missing_flutter_asset(self):
        with self.assertRaisesRegex(ValueError,'artwork'):
            verify(fixture(art=False))
