/// Un élément du plan : un médicament à prendre ou une mesure à noter, chaque jour à une heure fixe.
class PlanItem {
  final String id;
  final String type; // 'med' ou 'mesure'
  final String label; // ex. « Metformine 500 mg » ou « Glycémie »
  final String time; // 'HH:mm'
  final String? unit; // pour une mesure, ex. « mmol/L »
  final double? low; // seuil bas fixé par le soignant (facultatif)
  final double? high; // seuil haut fixé par le soignant (facultatif)

  const PlanItem({
    required this.id,
    required this.type,
    required this.label,
    required this.time,
    this.unit,
    this.low,
    this.high,
  });

  bool get isMesure => type == 'mesure';

  int get hour => int.parse(time.split(':')[0]);
  int get minute => int.parse(time.split(':')[1]);

  Map<String, dynamic> toMap() => {
        'id': id,
        'type': type,
        'label': label,
        'time': time,
        'unit': unit,
        'low': low,
        'high': high,
      };

  factory PlanItem.fromMap(Map<String, dynamic> m) => PlanItem(
        id: m['id'] as String,
        type: m['type'] as String,
        label: m['label'] as String,
        time: m['time'] as String,
        unit: m['unit'] as String?,
        low: (m['low'] as num?)?.toDouble(),
        high: (m['high'] as num?)?.toDouble(),
      );
}

/// Une question oui/non choisie par le soignant.
/// [alertIf] : réponse qui déclenche une alerte ('oui', 'non' ou null = jamais).
class Question {
  final String id;
  final String text;
  final String? alertIf;

  const Question({required this.id, required this.text, this.alertIf});

  Map<String, dynamic> toMap() => {'id': id, 'text': text, 'alertIf': alertIf};

  factory Question.fromMap(Map<String, dynamic> m) => Question(
        id: m['id'] as String,
        text: m['text'] as String,
        alertIf: m['alertIf'] as String?,
      );
}

class CarePlan {
  final String disease;
  final List<PlanItem> items;
  final List<Question> questions;

  const CarePlan({required this.disease, required this.items, required this.questions});

  static const vide = CarePlan(disease: '', items: [], questions: []);

  Map<String, dynamic> toMap() => {
        'disease': disease,
        'items': items.map((e) => e.toMap()).toList(),
        'questions': questions.map((e) => e.toMap()).toList(),
      };

  factory CarePlan.fromMap(Map<String, dynamic>? m) {
    if (m == null) return vide;
    return CarePlan(
      disease: (m['disease'] as String?) ?? '',
      items: ((m['items'] as List?) ?? [])
          .map((e) => PlanItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      questions: ((m['questions'] as List?) ?? [])
          .map((e) => Question.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}

/// Date du jour au format AAAA-MM-JJ (heure locale).
String jourDe(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
