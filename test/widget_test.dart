import 'package:flutter_test/flutter_test.dart';
import 'package:qingti_app/data/sample_decks.dart';
import 'package:qingti_app/models/question.dart';

void main() {
  test('Sample pharma safety deck contains reference question 18', () {
    final deck = SampleDecks.buildPharmaSafetyDeck();
    expect(deck.questions.length, 20);
    final q18 = deck.questions[17];
    expect(q18.type, QuestionType.thinking);
    expect(q18.stem, '制药过程事故可体现出哪些特点？');
    expect(q18.effectiveAnswerPoints.length, 3);
    expect(q18.effectiveAnswerPoints[0].title, '诱因多');
    expect(q18.effectiveAnswerPoints[1].title, '发展快');
    expect(q18.effectiveAnswerPoints[2].title, '影响广');
  });
}
