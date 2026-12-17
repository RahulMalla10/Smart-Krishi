class DiseaseGuidance {
  const DiseaseGuidance({
    required this.plantName,
    required this.diseaseName,
    required this.description,
    required this.treatment,
  });

  final String plantName;
  final String diseaseName;
  final String description;
  final String treatment;

  static const _entries = <String, DiseaseGuidance>{
    'APPLE_HEALTHY': DiseaseGuidance(
      plantName: 'Apple',
      diseaseName: 'Healthy',
      description: 'No disease pattern was identified in the leaf image.',
      treatment: 'No disease treatment is indicated. Keep monitoring the tree and maintain good orchard sanitation.',
    ),
    'APPLE_ROT': DiseaseGuidance(
      plantName: 'Apple',
      diseaseName: 'Fruit rot',
      description: 'Rotting fruit can be caused by fungal pathogens and spreads quickly in wet, crowded canopies.',
      treatment: 'Remove and discard rotted and mummified fruit, prune for airflow, and avoid leaving infected fruit in the orchard. Ask a local extension officer before using a labeled fungicide.',
    ),
    'APPLE_RUST': DiseaseGuidance(
      plantName: 'Apple',
      diseaseName: 'Rust',
      description: 'Apple rust fungi cause orange or yellow leaf spots and may reduce tree vigor.',
      treatment: 'Remove severely affected leaves and improve canopy airflow. Use locally recommended resistant varieties and ask an extension officer about nearby alternate hosts and any locally approved fungicide.',
    ),
    'APPLE_SCAB': DiseaseGuidance(
      plantName: 'Apple',
      diseaseName: 'Apple scab',
      description: 'Apple scab causes dark, olive-colored leaf lesions and can also mark fruit.',
      treatment: 'Collect fallen infected leaves, prune to improve airflow, and avoid overhead watering. Choose resistant varieties; apply only locally approved products according to their label.',
    ),
    'BANANA_HEALTHY': DiseaseGuidance(
      plantName: 'Banana',
      diseaseName: 'Healthy',
      description: 'No disease pattern was identified in the leaf image.',
      treatment: 'No disease treatment is indicated. Continue checking plants and use clean planting material.',
    ),
    'BANANA_PANAMA': DiseaseGuidance(
      plantName: 'Banana',
      diseaseName: 'Panama disease (Fusarium wilt)',
      description: 'This soil-borne wilt can cause yellowing and collapse; infected soil and planting material can spread it.',
      treatment: 'There is no reliable cure for an infected plant. Do not move soil, suckers, or tools from the affected area; clean tools, isolate and safely remove affected plants, and replant only with clean material of a resistant variety. Confirm with an extension officer.',
    ),
    'BANANA_SIGATOKA': DiseaseGuidance(
      plantName: 'Banana',
      diseaseName: 'Sigatoka leaf spot',
      description: 'Sigatoka fungi produce leaf streaks and spots that can reduce the green leaf area.',
      treatment: 'Remove heavily infected old leaves where practical, maintain spacing and drainage, and avoid excess nitrogen. If disease continues to spread, seek local advice on resistant varieties and approved fungicides.',
    ),
    'CORN_HEALTHY': DiseaseGuidance(
      plantName: 'Maize (corn)',
      diseaseName: 'Healthy',
      description: 'No disease pattern was identified in the leaf image.',
      treatment: 'No disease treatment is indicated. Continue scouting and rotate crops where possible.',
    ),
    'CORN_LEAF_BLIGHT': DiseaseGuidance(
      plantName: 'Maize (corn)',
      diseaseName: 'Leaf blight',
      description: 'Fungal leaf blights cause expanding lesions and may reduce photosynthesis.',
      treatment: 'Rotate away from maize, manage infected crop residue, and choose resistant seed when available. Avoid wetting leaves; consult local extension guidance if lesions spread.',
    ),
    'CORN_LEAF_GRAY_SPOT': DiseaseGuidance(
      plantName: 'Maize (corn)',
      diseaseName: 'Gray leaf spot',
      description: 'Gray leaf spot forms long, rectangular lesions, especially in warm, humid conditions.',
      treatment: 'Use resistant varieties, rotate crops, and manage infected residue to reduce carryover. Improve airflow and use fungicides only when locally recommended and label-approved.',
    ),
    'CORN_LEAF_RUST': DiseaseGuidance(
      plantName: 'Maize (corn)',
      diseaseName: 'Leaf rust',
      description: 'Rust fungi form powdery orange-brown pustules on leaves.',
      treatment: 'Plant resistant varieties where available and monitor crop spread. Remove volunteer maize between seasons and ask an extension officer whether any control is needed.',
    ),
    'PEPPER_BELL_BACTERIAL_SPOT': DiseaseGuidance(
      plantName: 'Bell pepper',
      diseaseName: 'Bacterial spot',
      description: 'Bacterial spot causes small, water-soaked lesions that may darken and spread in wet weather.',
      treatment: 'Use clean seed and disease-free transplants, avoid handling wet plants, and disinfect tools. Remove badly affected debris; ask local extension staff about resistant varieties and approved controls.',
    ),
    'PEPPER_BELL_HEALTHY': DiseaseGuidance(
      plantName: 'Bell pepper',
      diseaseName: 'Healthy',
      description: 'No disease pattern was identified in the leaf image.',
      treatment: 'No disease treatment is indicated. Keep the crop well ventilated and continue monitoring.',
    ),
    'POTATO_EARLY_BLIGHT': DiseaseGuidance(
      plantName: 'Potato',
      diseaseName: 'Early blight',
      description: 'Early blight commonly causes brown, target-like spots on older leaves.',
      treatment: 'Rotate crops, remove volunteer potatoes and infected debris, and avoid prolonged leaf wetness. Maintain balanced nutrition; use only locally recommended, label-approved fungicides.',
    ),
    'POTATO_HEALTHY': DiseaseGuidance(
      plantName: 'Potato',
      diseaseName: 'Healthy',
      description: 'No disease pattern was identified in the leaf image.',
      treatment: 'No disease treatment is indicated. Continue field scouting and use healthy seed potatoes.',
    ),
    'POTATO_LATE_BLIGHT': DiseaseGuidance(
      plantName: 'Potato',
      diseaseName: 'Late blight',
      description: 'Late blight can spread rapidly in cool, humid conditions and destroy potato foliage.',
      treatment: 'Promptly isolate and safely remove suspected infected plants; do not compost them. Avoid overhead irrigation, destroy volunteer potatoes, and contact local agricultural extension promptly for confirmation and locally approved control options.',
    ),
    'RICE_HEALTHY': DiseaseGuidance(
      plantName: 'Rice',
      diseaseName: 'Healthy',
      description: 'No disease pattern was identified in the leaf image.',
      treatment: 'No disease treatment is indicated. Keep scouting and use clean seed and balanced fertilizer.',
    ),
    'RICE_LEAF_BLAST': DiseaseGuidance(
      plantName: 'Rice',
      diseaseName: 'Leaf blast',
      description: 'Rice blast causes spindle-shaped leaf lesions and can spread quickly in favorable weather.',
      treatment: 'Grow locally recommended resistant varieties, use clean seed, avoid excessive nitrogen, and manage crop residues. Maintain recommended water management and consult an extension officer before applying a registered fungicide.',
    ),
    'RICE_LEAF_BLIGHT': DiseaseGuidance(
      plantName: 'Rice',
      diseaseName: 'Bacterial leaf blight',
      description: 'Bacterial leaf blight can cause water-soaked streaks and yellowing along leaf edges.',
      treatment: 'Use resistant varieties and clean seed, apply balanced fertilizer, and avoid injuring plants or moving through wet fields. Remove volunteer rice and seek local extension advice; antibiotics are not a recommended field cure.',
    ),
    'RICE_LEAF_BROWN_SPOT': DiseaseGuidance(
      plantName: 'Rice',
      diseaseName: 'Brown spot',
      description: 'Brown spot produces brown oval lesions and is often worse in stressed or nutrient-deficient crops.',
      treatment: 'Use healthy seed and locally recommended varieties, maintain balanced soil fertility and water, and manage infected residues. Ask an extension officer whether seed treatment is appropriate locally.',
    ),
    'STRAWBERRY_HEALTHY': DiseaseGuidance(
      plantName: 'Strawberry',
      diseaseName: 'Healthy',
      description: 'No disease pattern was identified in the leaf image.',
      treatment: 'No disease treatment is indicated. Continue monitoring and keep beds well ventilated.',
    ),
    'STRAWBERRY_LEAF_SCORCH': DiseaseGuidance(
      plantName: 'Strawberry',
      diseaseName: 'Leaf scorch',
      description: 'Leaf scorch causes small dark-purple spots that can merge into scorched-looking areas.',
      treatment: 'Remove old infected leaves, use clean transplants, and improve airflow. Water at soil level and avoid moving infected plant material between beds.',
    ),
    'TEA_ALGAL_SPOT': DiseaseGuidance(
      plantName: 'Tea',
      diseaseName: 'Algal spot',
      description: 'Algal spot appears as raised orange or rust-colored patches and is favored by humid, shaded conditions.',
      treatment: 'Prune for airflow and light, remove badly affected branches, and avoid excessive shade and prolonged leaf wetness. Confirm the diagnosis locally before considering any treatment.',
    ),
    'TEA_BROWN_BLIGHT': DiseaseGuidance(
      plantName: 'Tea',
      diseaseName: 'Brown blight',
      description: 'Brown blight causes brown leaf lesions that may expand in moist conditions.',
      treatment: 'Remove infected fallen leaves, prune to improve airflow, and keep tools clean. Maintain balanced nutrition and ask a tea extension specialist about locally suitable controls.',
    ),
    'TEA_HEALTHY': DiseaseGuidance(
      plantName: 'Tea',
      diseaseName: 'Healthy',
      description: 'No disease pattern was identified in the leaf image.',
      treatment: 'No disease treatment is indicated. Continue routine plucking and monitoring.',
    ),
    'TEA_RED_LEAF_SPOT': DiseaseGuidance(
      plantName: 'Tea',
      diseaseName: 'Red leaf spot',
      description: 'Red leaf spot produces reddish lesions and is often associated with persistently damp foliage.',
      treatment: 'Remove affected leaves and improve airflow through pruning. Avoid prolonged leaf wetness and seek local tea-extension advice if symptoms continue to spread.',
    ),
    'TOMATO_BACTERIAL_SPOT': DiseaseGuidance(
      plantName: 'Tomato',
      diseaseName: 'Bacterial spot',
      description: 'Bacterial spot creates small dark or water-soaked lesions on leaves and fruit.',
      treatment: 'Use clean seed and transplants, rotate away from tomato and pepper, avoid working with wet plants, and sanitize tools. Remove infected debris and ask extension staff about resistant varieties and approved options.',
    ),
    'TOMATO_EARLY_BLIGHT': DiseaseGuidance(
      plantName: 'Tomato',
      diseaseName: 'Early blight',
      description: 'Early blight typically produces dark, target-like leaf spots, beginning on older foliage.',
      treatment: 'Remove affected lower leaves, rotate crops, mulch to reduce soil splash, and water at the soil level. Maintain airflow and use only locally recommended, label-approved fungicides if needed.',
    ),
    'TOMATO_HEALTHY': DiseaseGuidance(
      plantName: 'Tomato',
      diseaseName: 'Healthy',
      description: 'No disease pattern was identified in the leaf image.',
      treatment: 'No disease treatment is indicated. Continue monitoring and water at the soil level.',
    ),
    'TOMATO_LATE_BLIGHT': DiseaseGuidance(
      plantName: 'Tomato',
      diseaseName: 'Late blight',
      description: 'Late blight can rapidly cause water-soaked lesions and crop loss in cool, humid weather.',
      treatment: 'Remove suspected infected plants and do not compost them. Avoid overhead watering, improve airflow, and contact local extension promptly for confirmation and locally approved controls.',
    ),
    'TOMATO_LEAF_MOLD': DiseaseGuidance(
      plantName: 'Tomato',
      diseaseName: 'Leaf mold',
      description: 'Leaf mold is favored by high humidity and commonly develops on the undersides of leaves.',
      treatment: 'Increase spacing and ventilation, remove infected lower leaves, and water at the soil level. Avoid prolonged humidity and use resistant varieties where available.',
    ),
    'TOMATO_MOSAIC_VIRUS': DiseaseGuidance(
      plantName: 'Tomato',
      diseaseName: 'Mosaic virus',
      description: 'Mosaic viruses can cause mottled leaves, distortion, and stunted growth; symptoms can resemble other problems.',
      treatment: 'There is no cure for an infected plant. Remove confirmed infected plants, clean hands and tools, use virus-free seed/transplants, and control weeds that may host the virus. Get local confirmation before removing plants.',
    ),
    'TOMATO_SEPTORIA_LEAF_SPOT': DiseaseGuidance(
      plantName: 'Tomato',
      diseaseName: 'Septoria leaf spot',
      description: 'Septoria leaf spot causes many small circular spots with pale centers, usually on lower leaves.',
      treatment: 'Remove affected lower leaves and plant debris, rotate crops, mulch against soil splash, and water at soil level. Improve airflow and follow local guidance for any approved fungicide.',
    ),
    'TOMATO_TARGET_SPOT': DiseaseGuidance(
      plantName: 'Tomato',
      diseaseName: 'Target spot',
      description: 'Target spot produces brown circular lesions with concentric rings and can affect leaves and fruit.',
      treatment: 'Remove infected leaves and crop debris, improve spacing and airflow, and avoid overhead irrigation. Rotate crops and seek local extension advice if the disease continues spreading.',
    ),
  };

  static DiseaseGuidance forClassName(String className) {
    final guidance = _entries[className];
    if (guidance != null) return guidance;

    final unmappedClass = RegExp(r'^UNMAPPED_CLASS_(\d+)$').firstMatch(className);
    if (unmappedClass != null) {
      return DiseaseGuidance(
        plantName: 'Unidentified plant',
        diseaseName: 'Unmapped model class ${unmappedClass.group(1)}',
        description:
            'The model selected a class that has no name in the supplied class-label file. This result cannot identify a plant or confirm a disease.',
        treatment:
            'Do not apply disease-specific treatment based on this result. Take a clear close-up photo and ask a local agricultural extension officer to identify the plant and symptoms.',
      );
    }

    throw FormatException(
      'No disease guidance found for model class "$className".',
    );
  }
}
