import importlib.util
from pathlib import Path
import tempfile
import unittest
import xml.etree.ElementTree as ET

spec = importlib.util.spec_from_file_location('prepare', Path(__file__).with_name('prepare_moonlight.py'))
prepare = importlib.util.module_from_spec(spec)
spec.loader.exec_module(prepare)


class EmbeddedManifestTests(unittest.TestCase):
    def test_only_streaming_usb_and_help_are_manifest_roots(self):
        with tempfile.TemporaryDirectory() as directory:
            source, target = Path(directory) / 'source.xml', Path(directory) / 'embedded.xml'
            components = ''.join(
                f'<activity android:name="{name}"/>'
                for name in prepare.EMBEDDED_COMPONENTS | prepare.SHELL_COMPONENTS
            )
            source.write_text('<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
                              f'<application>{components}</application></manifest>')
            prepare.private_manifest(source, target)
            kept = {entry.get(prepare.ANDROID + 'name') for entry in ET.parse(target).getroot().find('application')}
            self.assertEqual(kept, prepare.EMBEDDED_COMPONENTS)
            source.write_text('<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
                              '<application><service android:name=".NewInputService"/></application></manifest>')
            with self.assertRaisesRegex(ValueError, 'Review new'):
                prepare.private_manifest(source, target)

    def test_source_manifest_cannot_export_components_or_replace_host_policy(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / 'original.xml'
            target = Path(directory) / 'embedded.xml'
            source.write_text('''<manifest xmlns:android="http://schemas.android.com/apk/res/android">
              <uses-permission android:name="com.android.providers.tv.permission.WRITE_EPG_DATA"/>
              <application android:allowBackup="true" android:networkSecurityConfig="@xml/other">
                <activity android:name=".Game" android:exported="true" android:launchMode="singleTask" android:theme="@style/StreamTheme">
                  <intent-filter><action android:name="android.intent.action.MAIN"/></intent-filter>
                </activity>
                <service android:name=".discovery.DiscoveryService" android:exported="true"/>
                <provider android:name=".PosterContentProvider" android:exported="true"/>
              </application></manifest>''')
            prepare.private_manifest(source, target)
            root = ET.parse(target).getroot()
            app = root.find('application')
            self.assertEqual(app.attrib, {})
            self.assertEqual(root.findall('uses-permission'), [])
            self.assertEqual(app.findall('provider'), [])
            self.assertEqual(app.findall('.//intent-filter'), [])
            for component in app:
                self.assertEqual(component.get(prepare.ANDROID + 'exported'), 'false')
                self.assertTrue(component.get(prepare.ANDROID + 'name').startswith('com.limelight.'))
                self.assertNotIn(prepare.ANDROID + 'launchMode', component.attrib)
            self.assertEqual(app.find('activity').get(prepare.ANDROID + 'theme'), '@style/StreamTheme')

    def test_cancel_patch_is_bounded_and_fails_closed_if_upstream_changes(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'NvHTTP.java'
            path.write_text('public class NvHTTP {\n.readTimeout(0, TimeUnit.MILLISECONDS)\n}')
            prepare.patch_http(path)
            self.assertIn('callTimeout(90, TimeUnit.SECONDS)', path.read_text())
            self.assertEqual(path.read_text().count('dispatcher().cancelAll()'), 3)
            path.write_text('public class Different {}')
            with self.assertRaises(ValueError):
                prepare.patch_http(path)

    def test_nonfinal_resources_accept_numeric_cases_and_reject_resource_labels(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / 'Dispatch.java'
            source.write_text('class Dispatch { static final int MENU = 1; void run(int id) {'
                              'switch (id) { case MENU: break; } } }')
            prepare.validate_nonfinal_resources(root)
            for body in [
                'case R.id.action: break;',
                'case com.limelight.R.id.action: break;',
                'case R.id.action -> work();',
                'import static com.limelight.R.id.action; case action: break;',
                'static final int ALIAS = R.id.action; case ALIAS: break;',
            ]:
                with self.subTest(body=body):
                    source.write_text(body)
                    with self.assertRaisesRegex(ValueError, 'Resource ID case'):
                        prepare.validate_nonfinal_resources(root)

    def test_crypto_patch_preserves_algorithms_and_removes_provider_lookup(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / 'AndroidCryptoProvider.java'
            source.write_text('''import java.security.Provider;
import org.bouncycastle.jce.provider.BouncyCastleProvider;
    private static final Provider bcProvider = new BouncyCastleProvider();
CertificateFactory.getInstance("X.509", bcProvider);
KeyFactory.getInstance("RSA", bcProvider);
KeyPairGenerator.getInstance("RSA", bcProvider);
new JcaContentSignerBuilder("SHA256withRSA").setProvider(bcProvider).build(key);
new JcaX509CertificateConverter().setProvider(bcProvider).getCertificate(cert);
''')
            prepare.patch_crypto(source)
            result = source.read_text()
            self.assertNotIn('bcProvider', result)
            self.assertNotIn('BouncyCastleProvider', result)
            for algorithm in ['"X.509"', '"RSA"', '"SHA256withRSA"']:
                self.assertIn(algorithm, result)
            with self.assertRaisesRegex(ValueError, 'crypto compatibility'):
                prepare.patch_crypto(source)


if __name__ == '__main__':
    unittest.main()
