const profileGoals = <String, String>{
  'GENERAL_FITNESS': 'Bienestar general',
  'STRENGTH': 'Fuerza',
  'MUSCLE_GAIN': 'Ganar músculo',
  'ENDURANCE': 'Resistencia',
  'MOBILITY': 'Movilidad',
};
const profileExperience = <String, String>{
  'BEGINNER': 'Principiante',
  'INTERMEDIATE': 'Intermedio',
  'ADVANCED': 'Avanzado',
};
const profileEquipment = <String, String>{
  'BODYWEIGHT': 'Peso corporal',
  'DUMBBELLS': 'Mancuernas',
  'BARBELL': 'Barra',
  'RESISTANCE_BANDS': 'Bandas',
  'MACHINES': 'Máquinas',
  'KETTLEBELL': 'Pesa rusa',
  'BENCH': 'Banco',
  'PULL_UP_BAR': 'Barra de dominadas',
};

class SportsProfile {
  final int version;
  final String? goal;
  final String? experience;
  final List<int> availableDays;
  final int? minutesPerSession;
  final List<String> equipment;
  final List<String> trainingAdaptations;
  final String? trainingAdaptationNotes;
  final List<String> sharedFields;
  const SportsProfile({
    this.version = 0,
    this.goal,
    this.experience,
    this.availableDays = const [],
    this.minutesPerSession,
    this.equipment = const [],
    this.trainingAdaptations = const [],
    this.trainingAdaptationNotes,
    this.sharedFields = const [],
  });
  factory SportsProfile.fromJson(Map<String, dynamic> json) => SportsProfile(
    version: json['version'] as int,
    goal: json['goal'] as String?,
    experience: json['experience'] as String?,
    availableDays: List<int>.from(json['availableDays'] as List),
    minutesPerSession: json['minutesPerSession'] as int?,
    equipment: List<String>.from(json['equipment'] as List),
    trainingAdaptations: List<String>.from(
      json['trainingAdaptations'] as List? ?? const [],
    ),
    trainingAdaptationNotes: json['trainingAdaptationNotes'] as String?,
    sharedFields: List<String>.from(json['sharedFields'] as List),
  );
  Map<String, dynamic> toJson() => {
    'version': version,
    'goal': goal,
    'experience': experience,
    'availableDays': availableDays,
    'minutesPerSession': minutesPerSession,
    'equipment': equipment,
    'trainingAdaptations': trainingAdaptations,
    if (trainingAdaptationNotes != null)
      'trainingAdaptationNotes': trainingAdaptationNotes,
    'sharedFields': sharedFields,
  };
}
