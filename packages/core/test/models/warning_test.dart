// ABOUTME: Tests the structured Warning model and its JSON representation.
// ABOUTME: Covers equality, immutable context, and previously serialized warnings.
import 'package:test/test.dart';
import 'package:race_fueling_core/src/models/warning.dart';

void main() {
  Warning gutWarning({Map<String, Object?>? context}) => Warning(
    severity: Severity.critical,
    code: WarningCode.gutToleranceExceeded,
    title: 'Gut tolerance exceeded',
    detail: 'Peak 102 g/hr at 03:15.',
    context: context,
  );

  group('Warning', () {
    test('omits absent context when serialized', () {
      final warning = gutWarning();
      expect(warning.context, isNull);
      expect(warning.toJson(), isNot(contains('context')));
    });

    test('retains an immutable copy of the context', () {
      final context = <String, Object?>{'timeSeconds': 11700};
      final warning = gutWarning(context: context);
      context['timeSeconds'] = 0;
      expect(warning.context, {'timeSeconds': 11700});
      expect(() => warning.context?['timeSeconds'] = 0, throwsUnsupportedError);
    });

    test('JSON round-trip', () {
      final warning = gutWarning(context: {'timeSeconds': 11700});
      final json = warning.toJson();
      expect(json, {
        'severity': 'critical',
        'code': 'gutToleranceExceeded',
        'title': 'Gut tolerance exceeded',
        'detail': 'Peak 102 g/hr at 03:15.',
        'context': {'timeSeconds': 11700},
      });
      expect(Warning.fromJson(json), warning);
    });

    test('reads previously serialized warnings with their original text', () {
      final warning = Warning.fromJson({
        'severity': 'advisory',
        'message': 'Long gap — 40 min.',
        'entryIndex': 5,
      });
      expect(warning.severity, Severity.advisory);
      expect(warning.code, WarningCode.unspecified);
      expect(warning.title, 'Plan warning');
      expect(warning.detail, 'Long gap — 40 min.');
      expect(warning.context, {'entryIndex': 5});
    });
  });

  group('Severity', () {
    test('has critical and advisory values', () {
      expect(Severity.values, contains(Severity.critical));
      expect(Severity.values, contains(Severity.advisory));
    });
  });
}
