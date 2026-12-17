import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:krishi_smart/core/utils/nepali_transliterator.dart';
import 'package:krishi_smart/core/widgets/nepali_roman_text_field.dart';

void main() {
  test('preserves Nepali text pasted into the transliterator', () {
    expect(NepaliTransliterator.fromRoman('टमाटर'), 'टमाटर');
  });

  test('transliterates common Nepali product names', () {
    expect(NepaliTransliterator.fromRoman('golbheda'), 'गोलभेडा');
    expect(NepaliTransliterator.fromRoman('krishi'), 'कृषि');
  });

  testWidgets('allows editing and pasting Nepali in the output field', (
    tester,
  ) async {
    String? value;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NepaliRomanTextField(
            label: 'Name',
            nepaliLabel: 'Nepali text',
            onNepaliChanged: (text) => value = text,
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).at(1), 'टमाटर');

    expect(value, 'टमाटर');
  });
}
