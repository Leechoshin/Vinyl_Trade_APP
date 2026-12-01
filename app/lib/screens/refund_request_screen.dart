import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api.dart';

const _reasons = {
  'condition_mismatch': '상태가 설명과 달라요 (등급 2단계 이상, 적지 않은 튐·휨)',
  'wrong_item': '다른 상품이 왔어요 (판본, 구성품 누락)',
  'grade_one_step': '등급이 1단계 정도 낮아요',
  'shipping_damage': '배송 중 파손됐어요',
  'changed_mind': '단순 불만족 (왕복 배송비 본인 부담)',
};

/// 환불 요청: 사유 + 설명 + 사진(필수). 배송 완료 후 72시간 안에만.
class RefundRequestScreen extends StatefulWidget {
  const RefundRequestScreen({super.key, required this.orderId});

  final String orderId;

  @override
  State<RefundRequestScreen> createState() => _RefundRequestScreenState();
}

class _RefundRequestScreenState extends State<RefundRequestScreen> {
  String _reason = 'condition_mismatch';
  final _detail = TextEditingController();
  final List<Uint8List> _photos = [];
  bool _busy = false;

  Future<void> _submit() async {
    if (_detail.text.trim().isEmpty || _photos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('설명과 사진을 넣어 주세요. 튐·잡음이면 재생 영상도 함께 올려 주세요.')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final paths = <String>[];
      for (final p in _photos) {
        paths.add(await Api.uploadPhoto(p, bucket: 'refund-evidence'));
      }
      await Api.requestRefund(orderId: widget.orderId, reason: _reason, detail: _detail.text.trim(), evidence: paths);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('환불 요청')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final e in _reasons.entries)
            RadioListTile<String>(
              value: e.key,
              groupValue: _reason,
              title: Text(e.value),
              onChanged: (v) => setState(() => _reason = v!),
            ),
          TextField(
            controller: _detail,
            decoration: const InputDecoration(labelText: '무엇이 다른지 적어 주세요'),
            maxLines: 4,
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in _photos) Image.memory(p, width: 80, height: 80, fit: BoxFit.cover),
            OutlinedButton.icon(
              onPressed: () async {
                final files = await ImagePicker().pickMultiImage(imageQuality: 85, maxWidth: 2000);
                for (final f in files) {
                  _photos.add(await f.readAsBytes());
                }
                setState(() {});
              },
              icon: const Icon(Icons.add_a_photo),
              label: const Text('사진 추가'),
            ),
          ]),
          const SizedBox(height: 16),
          const Text('판매자가 48시간 안에 응답해요. 응답이 없으면 자동으로 수락돼요.'),
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : _submit, child: const Text('환불 요청하기')),
        ],
      ),
    );
  }
}
