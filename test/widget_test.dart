import 'package:flutter_test/flutter_test.dart';
import 'package:telesuivi/models.dart';
import 'package:telesuivi/templates.dart';

void main() {
  test('Un plan se relit à l\'identique', () {
    const plan = CarePlan(
      disease: 'Diabète',
      items: [PlanItem(id: 'a', type: 'mesure', label: 'Glycémie', time: '08:00', unit: 'mmol/L', low: 4, high: 10)],
      questions: [Question(id: 'q', text: 'Malaise ?', alertIf: 'oui')],
    );
    final relu = CarePlan.fromMap(plan.toMap());
    expect(relu.items.single.high, 10);
    expect(relu.questions.single.alertIf, 'oui');
  });

  test('Aucun modèle ne fixe de seuil : c\'est le rôle du soignant', () {
    for (final m in modeles) {
      for (final it in m.items) {
        expect(it.low, isNull);
        expect(it.high, isNull);
      }
    }
  });
}
