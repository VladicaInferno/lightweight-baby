import 'package:intl/intl.dart';

import 'l10n_uk.dart';
import 'models.dart';
import 'store.dart';

/// App languages. English is the source text: `tr('Save')` returns the
/// Ukrainian text when Ukrainian is on, and the English one otherwise (also
/// for any text that has no translation yet).
const appLanguages = {'en': 'English', 'uk': 'Українська'};

String get appLang => AppStore.instance.settings.language;

/// Translates [en]. `{0}`, `{1}`… in the text are replaced by [args].
String tr(String en, [List<Object?> args = const []]) {
  var s = appLang == 'uk' ? (uk[en] ?? en) : en;
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i] ?? ''}');
  }
  return s;
}

/// Locale for date formats (month and weekday names).
String get dateLocale => appLang == 'uk' ? 'uk' : 'en_US';

/// DateFormat in the app language.
DateFormat df(String pattern) => DateFormat(pattern, dateLocale);

/// Exercise name in the app language (custom exercises keep their name).
String exName(Exercise e) =>
    appLang == 'uk' && !e.custom ? (ukExercises[e.id] ?? e.name) : e.name;

/// How a workout's calories are shown.
extension KcalText on Session {
  /// "≈" in front of a number the app estimated itself.
  String get kcalApprox => kcalSrc == KcalSrc.hr ? '≈' : '';

  /// One line that says where the number comes from (null = nothing to say).
  String? get kcalNote => calories == null
      ? null
      : switch (kcalSrc) {
          KcalSrc.watch => tr(
            'Burned by this workout alone, from the watch (active calories, the big number in Mi Fitness). Total calories there also include what the body burns at rest.',
          ),
          KcalSrc.hr => tr(
            '≈ The app estimated this from your heart rate: the watch has not sent its calories yet. It is replaced by itself once they arrive.',
          ),
          KcalSrc.manual => tr(
            'Calories typed by hand: syncing never changes them.',
          ),
          _ => null,
        };
}

/// Names the user can edit (plan, training day, watch workout) are shown
/// translated only when they are still the app's own default text, such as
/// the starter plan's day names or a watch workout type; anything the user
/// typed is shown as is.
String trName(String s) {
  if (appLang != 'uk') return s;
  final t = uk[s];
  if (t != null) return t;
  final m = RegExp(r'^(.*) \((.*)\)$').firstMatch(s);
  if (m != null && uk[m[1]!] != null) return '${uk[m[1]!]} (${m[2]})';
  return s;
}
