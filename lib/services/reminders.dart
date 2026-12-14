import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models.dart';

/// Rappels programmés SUR LE TÉLÉPHONE : ils sonnent même sans réseau
/// et même application fermée. Aucune IA ici : de simples alarmes.
class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _pret = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'rappels_traitement',
      'Rappels de traitement',
      channelDescription: 'Rappels de prise et de mesure fixés par votre soignant',
      importance: Importance.max,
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
    );
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    await android?.requestExactAlarmsPermission();
    _pret = true;
  }

  static String _texte(PlanItem it) =>
      it.isMesure ? 'Notez votre mesure : ${it.label}' : 'Prenez : ${it.label}';

  /// Reprogramme tous les rappels quotidiens à partir du plan.
  static Future<void> scheduleDaily(CarePlan plan) async {
    if (!_pret) return;
    await _plugin.cancelAll();
    for (var i = 0; i < plan.items.length; i++) {
      final it = plan.items[i];
      final now = tz.TZDateTime.now(tz.local);
      var quand = tz.TZDateTime(tz.local, now.year, now.month, now.day, it.hour, it.minute);
      if (!quand.isAfter(now)) quand = quand.add(const Duration(days: 1));
      await _programmer(i, _texte(it), quand, quotidien: true);
    }
  }

  /// « +15 min » : un rappel unique 15 minutes plus tard.
  static Future<void> snooze(PlanItem it) async {
    if (!_pret) return;
    final quand = tz.TZDateTime.now(tz.local).add(const Duration(minutes: 15));
    await _programmer(10000 + (it.id.hashCode & 0xFFFF), _texte(it), quand, quotidien: false);
  }

  /// Programme à l'heure exacte si l'utilisateur l'a autorisé ; sinon à quelques
  /// minutes près, plutôt que de perdre le rappel.
  static Future<void> _programmer(int id, String texte, tz.TZDateTime quand,
      {required bool quotidien}) async {
    for (final mode in [
      AndroidScheduleMode.exactAllowWhileIdle,
      AndroidScheduleMode.inexactAllowWhileIdle,
    ]) {
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: 'Rappel HFolow',
          body: texte,
          scheduledDate: quand,
          notificationDetails: _details,
          androidScheduleMode: mode,
          matchDateTimeComponents: quotidien ? DateTimeComponents.time : null,
        );
        return;
      } catch (_) {
        // essai suivant
      }
    }
  }

  /// Supprime tous les rappels (déconnexion ou suppression du compte).
  static Future<void> toutAnnuler() async {
    if (_pret) await _plugin.cancelAll();
  }
}
