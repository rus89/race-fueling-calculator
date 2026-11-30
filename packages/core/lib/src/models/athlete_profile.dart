// ABOUTME: Defines the AthleteProfile model with gut tolerance and unit preferences.
// ABOUTME: Used by the plan engine to validate carb intake against trained capacity.
import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';

part 'athlete_profile.g.dart';

enum UnitSystem {
  @JsonValue('metric')
  metric,
  @JsonValue('imperial')
  imperial,
}

@JsonSerializable()
class AthleteProfile extends Equatable {
  final double gutToleranceGPerHr;
  final UnitSystem unitSystem;
  final double? bodyWeightKg;
  @JsonKey(name: 'schema_version', defaultValue: 1)
  final int schemaVersion;

  const AthleteProfile({
    required this.gutToleranceGPerHr,
    required this.unitSystem,
    this.bodyWeightKg,
    this.schemaVersion = 1,
  }) : assert(
         gutToleranceGPerHr > 0 && gutToleranceGPerHr <= 200,
         'gutToleranceGPerHr must be in (0, 200]',
       ),
       assert(
         bodyWeightKg == null || bodyWeightKg > 0,
         'bodyWeightKg must be positive when provided',
       );

  /// Rolling intake above this rate triggers the critical gut warning.
  double get gutWarningThresholdGPerHr => gutToleranceGPerHr * 115 / 100;

  factory AthleteProfile.fromJson(Map<String, dynamic> json) {
    final gut = (json['gutToleranceGPerHr'] as num?)?.toDouble();
    // NaN bypasses `<= 0` because every comparison with NaN is false; the
    // finite check is the canonical defense for both NaN and Infinity.
    if (gut == null || !gut.isFinite || gut <= 0 || gut > 200) {
      throw FormatException(
        'Tolerance must be between 1 and 200 g/hr and finite '
        '(got ${_fmt(gut)}).',
      );
    }
    final weightJson = json['bodyWeightKg'];
    if (weightJson != null) {
      final weight = (weightJson as num).toDouble();
      if (!weight.isFinite || weight <= 0) {
        throw FormatException(
          'Body weight must be positive and finite '
          '(got ${_fmt(weight)} kg).',
        );
      }
    }
    return _$AthleteProfileFromJson(json);
  }

  static String _fmt(num? n) {
    if (n == null) return 'null';
    // NaN / +∞ / -∞ would crash `.truncateToDouble().toInt()`; render verbatim.
    if (n is double && !n.isFinite) return n.toString();
    return n == n.truncateToDouble() ? n.toInt().toString() : n.toString();
  }

  Map<String, dynamic> toJson() => _$AthleteProfileToJson(this);

  AthleteProfile copyWith({
    double? gutToleranceGPerHr,
    UnitSystem? unitSystem,
    double? bodyWeightKg,
  }) {
    return AthleteProfile(
      gutToleranceGPerHr: gutToleranceGPerHr ?? this.gutToleranceGPerHr,
      unitSystem: unitSystem ?? this.unitSystem,
      bodyWeightKg: bodyWeightKg ?? this.bodyWeightKg,
      schemaVersion: schemaVersion,
    );
  }

  @override
  List<Object?> get props => [gutToleranceGPerHr, unitSystem, bodyWeightKg];
}
