import 'package:flutter_test/flutter_test.dart';
import 'package:krishi_smart/features/disease_detection/data/disease_guidance.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('model guidance covers representative classes', () {
    const labels = <String>[
      'APPLE_HEALTHY',
      'BANANA_PANAMA',
      'CORN_LEAF_BLIGHT',
      'PEPPER_BELL_BACTERIAL_SPOT',
      'POTATO_LATE_BLIGHT',
      'RICE_LEAF_BROWN_SPOT',
      'STRAWBERRY_LEAF_SCORCH',
      'TEA_HEALTHY',
    ];
    for (final label in labels) {
      expect(
        () => DiseaseGuidance.forClassName(label),
        returnsNormally,
        reason: 'Missing disease guidance for $label',
      );
    }
  });

  test('healthy predictions have preventive guidance', () {
    final guidance = DiseaseGuidance.forClassName('RICE_HEALTHY');

    expect(guidance.plantName, 'Rice');
    expect(guidance.diseaseName, 'Healthy');
    expect(guidance.treatment, contains('No disease treatment'));
  });

  test('late blight guidance recommends prompt local confirmation', () {
    final guidance = DiseaseGuidance.forClassName('POTATO_LATE_BLIGHT');

    expect(guidance.plantName, 'Potato');
    expect(guidance.diseaseName, 'Late blight');
    expect(guidance.treatment, contains('extension promptly'));
  });

  test('unknown model classes fail explicitly', () {
    expect(
      () => DiseaseGuidance.forClassName('UNKNOWN_DISEASE'),
      throwsFormatException,
    );
  });

  test('unmapped model outputs do not invent plant or disease names', () {
    final guidance = DiseaseGuidance.forClassName('UNMAPPED_CLASS_37');

    expect(guidance.plantName, 'Unidentified plant');
    expect(guidance.diseaseName, 'Unmapped model class 37');
    expect(guidance.treatment, contains('Do not apply'));
  });
}
