import 'package:material_ui/material_ui.dart';

import '../models/grade.dart';
import '../services/api.dart';
import 'login_screen.dart';

/// 거래가 남기기 (아래에서 올라오는 창). 로그인이 안 돼 있으면 먼저 로그인.
class ReportPriceSheet extends StatefulWidget {
  const ReportPriceSheet({super.key, required this.releaseId});

  final int releaseId;

  @override
  State<ReportPriceSheet> createState() => _ReportPriceSheetState();
}

class _ReportPriceSheetState extends State<ReportPriceSheet> {
  final _price = TextEditingController();
  Grade _grade = Grade.ex;
  String _source = 'bunjang';
  DateTime _tradedOn = DateTime.now();
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (!isLoggedIn) {
      final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
      if (ok != true || !mounted) return;
    }
    final price = int.tryParse(_price.text.replaceAll(RegExp(r'[^0-9]'), ''));
    if (price == null || price < 1000) {
      setState(() => _error = '1,000원 이상으로 입력해 주세요');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.addReport(
        releaseId: widget.releaseId,
        priceKrw: price,
        grade: _grade,
        tradedOn: _tradedOn,
        source: _source,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('거래가 남기기', style: text.titleLarge),
            const SizedBox(height: 4),
            const Text('실제로 사고판 가격을 남겨 주세요. 다른 분들이 국내 시세를 아는 데 쓰여요.'),
            const SizedBox(height: 16),
            TextField(
              controller: _price,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '가격', suffixText: '원'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<Grade>(
              initialValue: _grade,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '판 등급'),
              items: [
                for (final g in Grade.values)
                  DropdownMenuItem(value: g, child: Text('${g.code}  ${g.description}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (g) => setState(() => _grade = g!),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _source,
              decoration: const InputDecoration(labelText: '어디서 거래했나요'),
              items: [
                for (final e in tradeSources.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (s) => setState(() => _source = s!),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('거래한 날'),
              subtitle: Text('${_tradedOn.year}년 ${_tradedOn.month}월 ${_tradedOn.day}일'),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _tradedOn,
                  firstDate: DateTime.now().subtract(const Duration(days: 365 * 2)),
                  lastDate: DateTime.now(),
                );
                if (d != null) setState(() => _tradedOn = d);
              },
            ),
            if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(isLoggedIn ? '남기기' : '로그인하고 남기기'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
