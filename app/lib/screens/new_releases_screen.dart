import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/new_release.dart';
import '../services/api.dart';
import '../util/format.dart';

/// 새로 발매한 LP (국내 발매, 예스24).
/// - 국내 LP 신보를 발매일별로 묶어 보여 줌 (발매 예정이 맨 위)
/// - 앨범마다 실제 발매가(정가)와 예스24 판매가
/// - 앨범을 누르면 예스24 상품 페이지
class NewReleasesScreen extends StatefulWidget {
  const NewReleasesScreen({super.key});

  /// 화면 이름 (홈 버튼과 제목에 같이 씀)
  static const title = '새로 발매한 LP';

  @override
  State<NewReleasesScreen> createState() => _NewReleasesScreenState();
}

class _NewReleasesScreenState extends State<NewReleasesScreen> {
  List<NewReleaseDay> _days = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await Api.newReleases();
      if (mounted) setState(() => _days = groupByDay(items));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(NewReleasesScreen.title)),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Expanded(child: _body(context)),
          const _Yes24Credit(),
        ]),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_loading && _days.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_error != null && _days.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _load, child: const Text('다시 시도')),
          ]),
        ),
      );
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              '국내에서 발매한 LP예요. 앨범을 누르면 예스24 상품 페이지가 열려요.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
            ),
          ),
          if (_days.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text('지금은 새로 나온 국내 LP가 없어요.', textAlign: TextAlign.center),
            ),
          for (final day in _days) ...[
            _DayHeader(day: day, today: today),
            for (final item in day.items) _NewReleaseTile(item: item),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.today});

  final NewReleaseDay day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      color: scheme.surfaceContainerHigh,
      child: Row(children: [
        Icon(Icons.calendar_today, size: 16, color: scheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(dayHeader(day.date, today), style: Theme.of(context).textTheme.titleSmall)),
        Text('${day.items.length}장', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12)),
      ]),
    );
  }
}

class _NewReleaseTile extends StatelessWidget {
  const _NewReleaseTile({required this.item});

  final NewRelease item;

  static const _thumb = 64.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final placeholder = Container(
      width: _thumb,
      height: _thumb,
      color: scheme.surfaceContainerHighest,
      child: Icon(Icons.album, color: scheme.onSurfaceVariant),
    );
    final sale = item.priceSales != null && item.priceSales != item.priceStandard;
    return InkWell(
      onTap: () => launchUrl(Uri.parse(item.link), mode: LaunchMode.externalApplication),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: item.cover == null
                ? placeholder
                : Image.network(item.cover!,
                    width: _thumb, height: _thumb, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (item.artist.isNotEmpty)
                Text(item.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall),
              Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: text.titleSmall),
              if (item.label != null)
                Text(item.label!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text.rich(TextSpan(children: [
                TextSpan(
                  text: item.priceStandard == null ? '정가 정보 없음' : '정가 ${won(item.priceStandard!)}',
                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: scheme.primary),
                ),
                if (sale)
                  TextSpan(
                    text: '   예스24 ${won(item.priceSales!)}',
                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
              ])),
            ]),
          ),
          Icon(Icons.open_in_new, size: 18, color: scheme.onSurfaceVariant),
        ]),
      ),
    );
  }
}

/// 출처 표시 (예스24 OpenAPI 이용약관: 출처 표시 + 상품 링크)
class _Yes24Credit extends StatelessWidget {
  const _Yes24Credit();

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => launchUrl(Uri.parse('https://www.yes24.com'), mode: LaunchMode.externalApplication),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          '음반 정보·가격 제공: 예스24',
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
