import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models.dart';

/// Rappels programmés SUR LE TÉLÉPHONE : ils sonnent même sans réseau
/// et même application fermée. Aucune IA ici : de simples alarmes.
///
/// Version 1.1 : les rappels de médicament portent les boutons « Pris », « Pas pris »
/// et « +15 min ». Un toucher sur un bouton ouvre HFolow, qui enregistre la réponse
/// aussitôt, sans autre écran (sauf s'il reste des questions du soignant pour la journée).
class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _pret = false;

  /// Identifiants des boutons de notification.
  static const actionPris = 'pris';
  static const actionPasPris = 'pas_pris';
  static const actionReporter = 'reporter';

  /// Réponses aux notifications (toucher ou bouton), lues par l'écran du patient.
  static final _reponses = StreamController<NotificationResponse>.broadcast();
  static Stream<NotificationResponse> get reponses => _reponses.stream;

  /// Réponse qui a ouvert l'application alors qu'elle était fermée.
  static NotificationResponse? reponseDeDemarrage;

  static const _canal = 'rappels_traitement';
  static const _nomCanal = 'Rappels de traitement';
  static const _descCanal = 'Rappels de prise et de mesure fixés par votre soignant';

  static const _detailsMesure = NotificationDetails(
    android: AndroidNotificationDetails(
      _canal,
      _nomCanal,
      channelDescription: _descCanal,
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
    ),
  );

  static const _detailsMedicament = NotificationDetails(
    android: AndroidNotificationDetails(
      _canal,
      _nomCanal,
      channelDescription: _descCanal,
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction(actionPris, 'Pris',
            showsUserInterface: true, cancelNotification: true),
        AndroidNotificationAction(actionPasPris, 'Pas pris',
            showsUserInterface: true, cancelNotification: true),
        AndroidNotificationAction(actionReporter, '+15 min',
            showsUserInterface: true, cancelNotification: true),
      ],
    ),
  );

  static const _detailsRenouvellement = NotificationDetails(
    android: AndroidNotificationDetails(
      'renouvellement',
      'Renouvellement des médicaments',
      channelDescription: 'Avertit quand une boîte de médicaments arrive à sa fin',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
    ),
  );

  static Future<void> init() async {
    if (kIsWeb) return;
    tzdata.initializeTimeZones();
    try {
      final String nom = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(nom));
    } catch (_) {
      // Fuseau inconnu : on garde UTC plutôt que de bloquer l'application.
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: _reponses.add,
    );
    try {
      final depart = await _plugin.getNotificationAppLaunchDetails();
      if (depart != null && depart.didNotificationLaunchApp) {
        reponseDeDemarrage = depart.notificationResponse;
      }
    } catch (_) {
      // Pas d'information de démarrage : rien à faire.
    }
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    await android?.requestExactAlarmsPermission();
    _pret = true;
  }

  static String _texte(PlanItem it) =>
      it.isMesure ? 'Notez votre mesure : ${it.label}' : 'Prenez : ${it.label}';

  static NotificationDetails _details(PlanItem it) =>
      it.isMesure ? _detailsMesure : _detailsMedicament;

  /// Reprogramme tous les rappels quotidiens à partir du plan.
  static Future<void> scheduleDaily(CarePlan plan) async {
    if (!_pret) return;
    await _plugin.cancelAll();
    for (var i = 0; i < plan.items.length; i++) {
      final it = plan.items[i];
      final now = tz.TZDateTime.now(tz.local);
      var quand = tz.TZDateTime(tz.local, now.year, now.month, now.day, it.hour, it.minute);
      if (!quand.isAfter(now)) quand = quand.add(const Duration(days: 1));
      await _programmer(i, it, quand, quotidien: true);
    }
  }

  /// « +15 min » : un rappel unique 15 minutes plus tard.
  static Future<void> snooze(PlanItem it) async {
    if (!_pret) return;
    final quand = tz.TZDateTime.now(tz.local).add(const Duration(minutes: 15));
    await _programmer(10000 + (it.id.hashCode & 0xFFFF), it, quand, quotidien: false);
  }

  /// Programme à l'heure exacte si l'utilisateur l'a autorisé ; sinon à quelques
  /// minutes près, plutôt que de perdre le rappel. Le « payload » porte l'identifiant
  /// de l'élément du plan, pour savoir à quoi le patient répond.
  static Future<void> _programmer(int id, PlanItem it, tz.TZDateTime quand,
      {required bool quotidien}) async {
    for (final mode in [
      AndroidScheduleMode.exactAllowWhileIdle,
      AndroidScheduleMode.inexactAllowWhileIdle,
    ]) {
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: 'Rappel HFolow',
          body: _texte(it),
          scheduledDate: quand,
          notificationDetails: _details(it),
          androidScheduleMode: mode,
          matchDateTimeComponents: quotidien ? DateTimeComponents.time : null,
          payload: it.id,
        );
        return;
      } catch (_) {
        // essai suivant
      }
    }
  }

  /// Rappel de renouvellement : une notification immédiate, factuelle.
  static Future<void> renouvellement(String label, int jours) async {
    if (!_pret) return;
    final texte = jours <= 0
        ? 'Votre boîte de $label est vide d\'après vos prises. Pensez à la renouveler.'
        : 'Il vous reste environ $jours jour${jours > 1 ? 's' : ''} de $label. '
            'Pensez à renouveler votre ordonnance.';
    await _plugin.show(
      id: 20000 + (cleMedicament(label).hashCode & 0xFFFF),
      title: 'Renouvellement',
      body: texte,
      notificationDetails: _detailsRenouvellement,
    );
  }

  /// Supprime tous les rappels (déconnexion ou suppression du compte).
  static Future<void> toutAnnuler() async {
    if (_pret) await _plugin.cancelAll();
  }
}
