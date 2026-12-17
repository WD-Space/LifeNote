import 'package:flutter_test/flutter_test.dart';
import 'package:quanzi_flutter/models.dart';
import 'package:quanzi_flutter/widgets/note_card.dart';

Note _note({required String title, String status = 'approved'}) => Note.fromJson({
      'id': 'test',
      'author_id': 'u',
      'title': title,
      'status': status,
      'cover_w': 300,
      'cover_h': 400,
    });

void main() {
  test('estimateHeight accounts for title lines and review status', () {
    const cardW = 171.5;
    final short = NoteCard.estimateHeight(_note(title: '短标题'), cardW);
    final long = NoteCard.estimateHeight(
        _note(title: '这是一个足够长的标题用来触发两行显示效果并且不会超过两行'), cardW);
    final pending =
        NoteCard.estimateHeight(_note(title: '短标题', status: 'pending'), cardW);

    expect(long, greaterThan(short));
    expect(pending, greaterThan(short));
  });

  test('空 id 的损坏笔记不会让估高抛 RangeError', () {
    final bad = Note.fromJson({
      'id': '',
      'author_id': 'u',
      'title': '历史坏数据',
    });
    expect(() => NoteCard.estimateHeight(bad), returnsNormally);
  });
}
