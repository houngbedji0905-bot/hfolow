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

  test('Lien patient-soignant : les anciens comptes restent acceptés', () {
    expect(statutLien({}), 'aucun');
    expect(statutLien({'caregiverId': 's1'}), 'accepte');
    expect(statutLien({'caregiverId': 's1', 'linkStatus': 'en_attente'}), 'en_attente');
  });

  test('Un code expiré ou déjà utilisé est refusé', () {
    final maintenant = DateTime(2027, 1, 10);
    expect(invitationUtilisable(expireLe: DateTime(2027, 1, 11), utiliseePar: null, maintenant: maintenant), isTrue);
    expect(invitationUtilisable(expireLe: DateTime(2027, 1, 9), utiliseePar: null, maintenant: maintenant), isFalse);
    expect(invitationUtilisable(expireLe: DateTime(2027, 1, 11), utiliseePar: 'p1', maintenant: maintenant), isFalse);
  });

  test('Boîte de médicament : comprimés et jours restants', () {
    final s = Stock.fromMap({'initial': 30, 'parPrise': 1, 'prisesDepuis': 16})!;
    expect(s.restant, 14);
    expect(s.jours(2), 7);
    expect(Stock.fromMap({'prisesDepuis': 3}), isNull);
    expect(Stock.fromMap({'initial': 10, 'parPrise': 2, 'prisesDepuis': 9})!.restant, 0);
  });

  test('Clé de médicament stable', () {
    expect(cleMedicament('Metformine 500 mg'), 'metformine-500-mg');
    expect(cleMedicament('  //  '), 'medicament');
  });
}
