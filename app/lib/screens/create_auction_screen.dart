import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/grade.dart';
import '../services/api.dart';

/// 판매 등록: 음반 정보, 판·자켓 등급, 재생 상태 체크리스트, 사진 6장 이상, 경매 조건
class CreateAuctionScreen extends StatefulWidget {
  const CreateAuctionScreen({super.key, required this.onCreated});

  final VoidCallback onCreated;

  @override
  State<CreateAuctionScreen> createState() => _CreateAuctionScreenState();
}

class _CreateAuctionScreenState extends State<CreateAuctionScreen> {
  final _form = GlobalKey<FormState>();
  final _artist = TextEditingController();
  final _title = TextEditingController();
  final _label = TextEditingController();
  final _catalogNo = TextEditingController();
  final _country = TextEditingController();
  final _year = TextEditingController();
  final _pressing = TextEditingController();
  final _skipDetail = TextEditingController();
  final _description = TextEditingController();
  final _startPrice = TextEditingController(text: '10000');
  final _shippingFee = TextEditingController(text: '0');

  Grade _mediaGrade = Grade.ex;
  Grade _sleeveGrade = Grade.ex;
  bool _sealed = false;
  String _playTested = 'full';
  String _noise = 'none';
  bool _hasSkips = false;
  String _warp = 'none';
  bool _scuffs = false;
  final Map<String, bool> _sleeve = {
    'ringwear': false,
    'corner_wear': false,
    'seam_split': false,
    'discoloration': false,
    'writing_sticker': false,
    'inner_sleeve': true,
    'insert': false,
    'obi': false,
    'poster': false,
  };
  int _days = 7;
  int _endHour = 21;
  final List<Uint8List> _photos = [];
  bool _busy = false;

  static const _sleeveLabels = {
    'ringwear': '링웨어',
    'corner_wear': '모서리 닳음',
    'seam_split': '솔기 터짐',
    'discoloration': '변색·물얼룩',
    'writing_sticker': '낙서·스티커',
    'inner_sleeve': '이너 슬리브 있음',
    'insert': '인서트·가사지 있음',
    'obi': 'OBI(띠지) 있음',
    'poster': '포스터 있음',
  };

  Future<void> _pickPhotos() async {
    final files = await ImagePicker().pickMultiImage(imageQuality: 85, maxWidth: 2000);
    for (final f in files) {
      _photos.add(await f.readAsBytes());
    }
    setState(() {});
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_photos.length < 6) {
      _snack('사진은 6장 이상 필요해요 (자켓 앞·뒤, 판 A·B면, 라벨, 결함)');
      return;
    }
    if (!_sealed && (_mediaGrade == Grade.m || _sleeveGrade == Grade.m)) {
      _snack('M 등급은 미개봉 상품에만 쓸 수 있어요');
      return;
    }
    setState(() => _busy = true);
    try {
      final paths = <String>[];
      for (final p in _photos) {
        paths.add(await Api.uploadPhoto(p));
      }
      String? opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
      await Api.createAuction(
        record: {
          'artist': _artist.text.trim(),
          'title': _title.text.trim(),
          'label': opt(_label),
          'catalog_no': opt(_catalogNo),
          'country': opt(_country),
          'release_year': int.tryParse(_year.text),
          'pressing_note': opt(_pressing),
          'media_grade': _mediaGrade.code,
          'sleeve_grade': _sleeveGrade.code,
          'sealed': _sealed,
          'play_tested': _playTested,
          'surface_noise': _noise,
          'has_skips': _hasSkips,
          'skip_detail': _hasSkips ? opt(_skipDetail) : null,
          'warp': _warp,
          'scuffs_felt': _scuffs,
          'sleeve_checklist': _sleeve,
          'description': opt(_description),
          'photo_paths': paths,
        },
        startPrice: int.parse(_startPrice.text),
        durationDays: _days,
        endHour: _endHour,
        shippingFee: int.tryParse(_shippingFee.text) ?? 0,
      );
      _snack('경매를 등록했어요');
      widget.onCreated();
    } catch (e) {
      _snack(errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? '필수 입력이에요' : null;

  Widget _gradePicker(String label, Grade value, ValueChanged<Grade> onChanged) {
    return DropdownButtonFormField<Grade>(
      value: value,
      decoration: InputDecoration(labelText: label),
      isExpanded: true,
      items: [
        for (final g in Grade.values)
          DropdownMenuItem(value: g, child: Text('${g.code}  ${g.description}', overflow: TextOverflow.ellipsis)),
      ],
      onChanged: (g) => onChanged(g!),
    );
  }

  Widget _choice(String label, String value, Map<String, String> options, ValueChanged<String> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label),
        const SizedBox(height: 4),
        SegmentedButton<String>(
          segments: [for (final e in options.entries) ButtonSegment(value: e.key, label: Text(e.value))],
          selected: {value},
          onSelectionChanged: (s) => onChanged(s.first),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('판매하기')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('음반 정보', style: text.titleMedium),
            TextFormField(controller: _artist, decoration: const InputDecoration(labelText: '아티스트 *'), validator: _required),
            TextFormField(controller: _title, decoration: const InputDecoration(labelText: '앨범명 *'), validator: _required),
            TextFormField(controller: _label, decoration: const InputDecoration(labelText: '레이블')),
            TextFormField(controller: _catalogNo, decoration: const InputDecoration(labelText: '카탈로그 번호')),
            TextFormField(controller: _country, decoration: const InputDecoration(labelText: '발매 국가')),
            TextFormField(
              controller: _year,
              decoration: const InputDecoration(labelText: '발매 연도'),
              keyboardType: TextInputType.number,
            ),
            TextFormField(controller: _pressing, decoration: const InputDecoration(labelText: '초판·재판 등')),
            const SizedBox(height: 24),

            Text('등급', style: text.titleMedium),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('미개봉 (M 등급은 미개봉만)'),
              value: _sealed,
              onChanged: (v) => setState(() => _sealed = v),
            ),
            _gradePicker('판 등급 *', _mediaGrade, (g) => setState(() => _mediaGrade = g)),
            _gradePicker('자켓 등급 *', _sleeveGrade, (g) => setState(() => _sleeveGrade = g)),
            const SizedBox(height: 24),

            Text('재생 상태', style: text.titleMedium),
            _choice('재생 확인', _playTested, const {'full': '전곡', 'partial': '일부', 'none': '안 함'},
                (v) => setState(() => _playTested = v)),
            _choice('표면 잡음', _noise, const {'none': '없음', 'light': '약간', 'noticeable': '뚜렷함'},
                (v) => setState(() => _noise = v)),
            _choice('휨', _warp, const {'none': '없음', 'slight': '약간', 'affects_play': '재생 영향'},
                (v) => setState(() => _warp = v)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('튐·반복이 있어요'),
              value: _hasSkips,
              onChanged: (v) => setState(() => _hasSkips = v),
            ),
            if (_hasSkips)
              TextFormField(
                controller: _skipDetail,
                decoration: const InputDecoration(labelText: '위치 (예: B면 2번 트랙) *'),
                validator: _required,
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('손톱에 걸리는 흠집이 있어요'),
              value: _scuffs,
              onChanged: (v) => setState(() => _scuffs = v),
            ),
            const SizedBox(height: 12),
            Text('자켓·구성품', style: text.titleMedium),
            for (final k in _sleeve.keys)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_sleeveLabels[k]!),
                value: _sleeve[k],
                onChanged: (v) => setState(() => _sleeve[k] = v ?? false),
              ),
            TextFormField(
              controller: _description,
              decoration: const InputDecoration(labelText: '추가 설명'),
              maxLines: 4,
            ),
            const SizedBox(height: 24),

            Text('사진 (${_photos.length}/6장 이상)', style: text.titleMedium),
            const Text('자켓 앞·뒤, 판 A·B면(조명을 비스듬히), 라벨, 결함 확대'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < _photos.length; i++)
                GestureDetector(
                  onLongPress: () => setState(() => _photos.removeAt(i)),
                  child: Image.memory(_photos[i], width: 80, height: 80, fit: BoxFit.cover),
                ),
              OutlinedButton.icon(onPressed: _pickPhotos, icon: const Icon(Icons.add_a_photo), label: const Text('추가')),
            ]),
            const SizedBox(height: 24),

            Text('경매 조건', style: text.titleMedium),
            TextFormField(
              controller: _startPrice,
              decoration: const InputDecoration(labelText: '시작가 (1,000원 이상, 100원 단위)', suffixText: '원'),
              keyboardType: TextInputType.number,
              validator: (v) {
                final n = int.tryParse(v ?? '');
                if (n == null || n < 1000 || n % 100 != 0) return '1,000원 이상, 100원 단위로 입력해 주세요';
                return null;
              },
            ),
            TextFormField(
              controller: _shippingFee,
              decoration: const InputDecoration(labelText: '배송비 (0 = 포함)', suffixText: '원'),
              keyboardType: TextInputType.number,
            ),
            _choice('경매 기간', '$_days', const {'3': '3일', '5': '5일', '7': '7일'},
                (v) => setState(() => _days = int.parse(v))),
            _choice('마감 시각', '$_endHour', const {'20': '20시', '21': '21시', '22': '22시', '23': '23시'},
                (v) => setState(() => _endHour = int.parse(v))),
            const SizedBox(height: 24),
            const Text('입찰이 들어온 뒤에는 등급·사진을 바꿀 수 없고 설명 추가만 가능해요.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy ? const Text('등록 중...') : const Text('경매 등록'),
            ),
          ],
        ),
      ),
    );
  }
}
