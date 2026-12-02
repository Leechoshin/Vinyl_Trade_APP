import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Discogs 약관이 요구하는 표시.
/// - 데이터 옆: "Data provided by Discogs." (해당 Discogs 페이지로 링크)
/// - 앱 어딘가 눈에 띄는 곳: 제휴 아님 문구 ([DiscogsDisclaimer])
class DataProvidedByDiscogs extends StatelessWidget {
  const DataProvidedByDiscogs({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          'Data provided by Discogs.',
          style: TextStyle(
            fontSize: 12,
            decoration: TextDecoration.underline,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

class DiscogsDisclaimer extends StatelessWidget {
  const DiscogsDisclaimer({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Text(
        "This application uses Discogs' API but is not affiliated with, sponsored or endorsed by Discogs.",
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}
