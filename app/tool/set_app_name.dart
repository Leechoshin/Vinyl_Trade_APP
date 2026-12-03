// 휴대폰 홈 화면에 보이는 앱 이름을 바꿉니다. (android/ 와 ios/ 폴더는 git에 없어서 이 스크립트로 고칩니다)
//
//   cd app
//   dart run tool/set_app_name.dart            # 기본값: 컬렉팅바이닐
//   dart run tool/set_app_name.dart "다른 이름"
//
// 안드로이드는 출시 빌드에 꼭 필요한 인터넷 권한과 링크 열기 설정도 함께 넣습니다. 여러 번 실행해도 괜찮습니다.
import 'dart:io';

void main(List<String> args) {
  final name = args.isEmpty ? '컬렉팅바이닐' : args.join(' ');
  var changed = false;

  final manifest = File('android/app/src/main/AndroidManifest.xml');
  if (manifest.existsSync()) {
    var xml = manifest.readAsStringSync();
    xml = xml.replaceFirst(RegExp(r'android:label="[^"]*"'), 'android:label="${_xml(name)}"');
    if (!xml.contains('android.permission.INTERNET')) {
      xml = xml.replaceFirstMapped(
        RegExp(r'(<manifest[^>]*>)'),
        (m) => '${m[1]}\n    <uses-permission android:name="android.permission.INTERNET"/>',
      );
    }
    if (!xml.contains('android:scheme="https"')) {
      const httpsQuery = '''
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="https" />
        </intent>''';
      if (xml.contains('<queries>')) {
        xml = xml.replaceFirst('<queries>', '<queries>\n$httpsQuery');
      } else {
        xml = xml.replaceFirst('</manifest>', '    <queries>\n$httpsQuery\n    </queries>\n</manifest>');
      }
    }
    manifest.writeAsStringSync(xml);
    stdout.writeln('안드로이드 앱 이름 → $name');
    changed = true;
  }

  final plist = File('ios/Runner/Info.plist');
  if (plist.existsSync()) {
    var text = plist.readAsStringSync();
    text = text.replaceFirstMapped(
      RegExp(r'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)'),
      (m) => '${m[1]}${_xml(name)}${m[2]}',
    );
    plist.writeAsStringSync(text);
    stdout.writeln('iOS 앱 이름 → $name');
    changed = true;
  }

  if (!changed) {
    stderr.writeln('android/ 폴더가 없어요. app 폴더에서 실행했는지, flutter create 를 했는지 확인해 주세요.');
    exitCode = 1;
  }
}

String _xml(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
