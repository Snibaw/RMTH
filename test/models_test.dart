import 'package:flutter_test/flutter_test.dart';
import 'package:raconte_moi_ton_histoire/data/models/models.dart';

void main() {
  Map<String, Object?> row({String text = '', bool? toldAloud}) => {
        'id': 1,
        'user_id': 'u1',
        'question_id': 100,
        'text': text,
        'created_at': '2026-12-07T10:00:00Z',
        'updated_at': '2026-12-07T10:00:00Z',
        if (toldAloud != null) 'told_aloud': toldAloud,
      };

  test('une page racontée à voix haute n\'a pas besoin de texte', () {
    final answer = Answer.fromJson(row(toldAloud: true));
    expect(answer.toldAloud, isTrue);
    expect(answer.isVoiceOnly, isTrue);
    expect(answer.preview, contains(Answer.toldAloudLabel));
  });

  test('une page écrite garde son texte en aperçu', () {
    final answer = Answer.fromJson(row(text: 'Ma maison d\'enfance'));
    expect(answer.toldAloud, isFalse);
    expect(answer.isVoiceOnly, isFalse);
    expect(answer.preview, 'Ma maison d\'enfance');
  });
}
